use crate::auth::{Error, error, internal, user_id};
use axum::{
    Json,
    extract::{Path, State},
    http::{HeaderMap, StatusCode},
};
use rand_core::{OsRng, RngCore};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sqlx::PgPool;
use uuid::Uuid;

#[derive(Serialize, sqlx::FromRow)]
struct Member {
    id: Uuid,
    display_name: String,
    avatar_version: Option<Uuid>,
    bio: String,
    birthday: Option<String>,
}

#[derive(Serialize)]
pub struct Family {
    id: Uuid,
    name: String,
    is_owner: bool,
    members: Vec<Member>,
    events: Vec<crate::events::FamilyEvent>,
}

#[derive(Deserialize)]
pub struct Create {
    name: String,
}
#[derive(Deserialize)]
pub struct Join {
    code: String,
}

pub async fn list(
    State(pool): State<PgPool>,
    headers: HeaderMap,
) -> Result<Json<Vec<Family>>, Error> {
    let user = user_id(&pool, &headers).await?;
    let rows = sqlx::query_as::<_, (Uuid, String, Uuid)>(
        r#"
            SELECT f.id, f.name, f.owner_id
            FROM families f
            JOIN family_members m
            ON f.id = m.family_id
            WHERE m.user_id = $1
            ORDER BY f.name, f.id
        "#,
    )
    .bind(user)
    .fetch_all(&pool)
    .await
    .map_err(|_| internal())?;
    let mut families = Vec::new();
    for (id, name, owner) in rows {
        let members = sqlx::query_as::<_, Member>(
            r#"
            SELECT u.id, u.display_name, u.avatar_version, u.bio, u.birthday
            FROM users u
            JOIN family_members m
            ON u.id = m.user_id
            WHERE m.family_id = $1 AND EXISTS (
                SELECT 1
                FROM family_members
                WHERE family_id = $1 AND user_id = $2)
            ORDER BY u.display_name, u.id
        "#,
        )
        .bind(id)
        .bind(user)
        .fetch_all(&pool)
        .await
        .map_err(|_| internal())?;
        let events = crate::events::list(&pool, id, user).await?;
        families.push(Family {
            id,
            name,
            is_owner: owner == user,
            members,
            events,
        });
    }
    Ok(Json(families))
}

// Create the family and its owner membership together.
pub async fn create(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<Create>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let name = input.name.trim();
    if name.is_empty() || name.chars().count() > 80 {
        return Err(error(StatusCode::BAD_REQUEST, "invalid_name"));
    }
    let id = Uuid::new_v4();
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    sqlx::query("INSERT INTO families(id,name,owner_id) VALUES ($1,$2,$3)")
        .bind(id)
        .bind(name)
        .bind(user)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;
    sqlx::query("INSERT INTO family_members(family_id,user_id) VALUES ($1,$2)")
        .bind(id)
        .bind(user)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;
    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::CREATED)
}

/// Generate six unbiased, cryptographically random lowercase letters or digits.
fn invite_code() -> String {
    const ALPHABET: &[u8] = b"abcdefghijklmnopqrstuvwxyz0123456789";
    let mut random = OsRng;
    let mut code = String::with_capacity(6);

    // Reject the last four byte values to avoid modulo bias.
    while code.len() < 6 {
        let mut byte = [0];
        random.fill_bytes(&mut byte);
        if byte[0] < 252 {
            code.push(ALPHABET[(byte[0] % 36) as usize] as char);
        }
    }

    code
}

fn valid_code(code: &str) -> bool {
    code.len() == 6
        && code
            .bytes()
            .all(|byte| byte.is_ascii_lowercase() || byte.is_ascii_digit())
}

pub async fn rename(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
    Json(input): Json<Create>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let name = input.name.trim();

    if name.is_empty() || name.chars().count() > 80 {
        return Err(error(StatusCode::BAD_REQUEST, "invalid_name"));
    }

    let result = sqlx::query("UPDATE families SET name=$1 WHERE id=$2 AND owner_id=$3")
        .bind(name)
        .bind(id)
        .bind(user)
        .execute(&pool)
        .await
        .map_err(|_| internal())?;

    if result.rows_affected() != 1 {
        return Err(error(StatusCode::FORBIDDEN, "forbidden"));
    }

    Ok(StatusCode::NO_CONTENT)
}

// Serialize invitation changes for each family and verify ownership on the server.
async fn lock_owned_family(
    tx: &mut sqlx::Transaction<'_, sqlx::Postgres>,
    id: Uuid,
    user: Uuid,
) -> Result<(), Error> {
    let owned: Option<Uuid> =
        sqlx::query_scalar("SELECT id FROM families WHERE id=$1 AND owner_id=$2 FOR NO KEY UPDATE")
            .bind(id)
            .bind(user)
            .fetch_optional(&mut **tx)
            .await
            .map_err(|_| internal())?;

    owned
        .map(|_| ())
        .ok_or_else(|| error(StatusCode::FORBIDDEN, "forbidden"))
}

/// Explicit rotation keeps the existing POST contract for older clients.
pub async fn invite(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<Json<Value>, Error> {
    let user = user_id(&pool, &headers).await?;
    issue_invite(&pool, id, user, false).await
}

/// Opening the invite dialog must not invalidate an invitation already sent.
pub async fn ensure_invite(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<Json<Value>, Error> {
    let user = user_id(&pool, &headers).await?;
    issue_invite(&pool, id, user, true).await
}

async fn issue_invite(
    pool: &PgPool,
    id: Uuid,
    user: Uuid,
    reuse_existing: bool,
) -> Result<Json<Value>, Error> {
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    lock_owned_family(&mut tx, id, user).await?;

    if reuse_existing {
        // Use database time for expiry and synchronize with concurrent joins.
        let current: Option<(String, i64)> = sqlx::query_as(
            r#"
            SELECT code, EXTRACT(EPOCH FROM expires_at)::bigint
            FROM family_invites
            WHERE family_id = $1 AND expires_at > now()
            FOR UPDATE
            "#,
        )
        .bind(id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(|_| internal())?;

        if let Some((code, expires_at)) = current {
            tx.commit().await.map_err(|_| internal())?;
            return Ok(Json(json!({
                "code": code,
                "expires_at": expires_at,
            })));
        }
    }

    // Return the previous code so rotation cannot immediately reissue it.
    let previous: Option<String> =
        sqlx::query_scalar("DELETE FROM family_invites WHERE family_id=$1 RETURNING code")
            .bind(id)
            .fetch_optional(&mut *tx)
            .await
            .map_err(|_| internal())?;

    for _ in 0..32 {
        let code = invite_code();
        if previous.as_deref() == Some(code.as_str()) {
            continue;
        }

        // Collisions are handled without aborting the transaction.
        let expiry: Option<i64> = sqlx::query_scalar(
            r#"
            INSERT INTO family_invites(code, family_id)
            VALUES ($1, $2)
            ON CONFLICT DO NOTHING
            RETURNING EXTRACT(EPOCH FROM expires_at)::bigint
            "#,
        )
        .bind(&code)
        .bind(id)
        .fetch_optional(&mut *tx)
        .await
        .map_err(|_| internal())?;

        if let Some(expires_at) = expiry {
            tx.commit().await.map_err(|_| internal())?;
            return Ok(Json(json!({
                "code": code,
                "expires_at": expires_at,
            })));
        }
    }

    Err(error(StatusCode::SERVICE_UNAVAILABLE, "invite_unavailable"))
}

pub async fn revoke_invite(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    lock_owned_family(&mut tx, id, user).await?;

    sqlx::query("DELETE FROM family_invites WHERE family_id=$1")
        .bind(id)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;

    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}

// Removing a member uses the same database cleanup as leaving a family.
// Personal wishes are detached, not deleted. The owner cannot remove themselves.
pub async fn remove_member(
    State(pool): State<PgPool>,
    Path((family_id, member_id)): Path<(Uuid, Uuid)>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;

    let result = sqlx::query(
        r#"
        DELETE FROM family_members m USING families f
        WHERE m.family_id=f.id AND f.id=$1 AND f.owner_id=$2
          AND m.user_id=$3 AND m.user_id<>f.owner_id
        "#,
    )
    .bind(family_id)
    .bind(user)
    .bind(member_id)
    .execute(&pool)
    .await
    .map_err(|_| internal())?;

    if result.rows_affected() != 1 {
        return Err(error(StatusCode::FORBIDDEN, "forbidden"));
    }

    Ok(StatusCode::NO_CONTENT)
}

// Charge attempts outside the join transaction, including invalid codes.
async fn charge_join_attempt(pool: &PgPool, user: Uuid) -> Result<(), Error> {
    let attempt: Option<i32> = sqlx::query_scalar(
        r#"
        INSERT INTO family_join_attempts(user_id, attempts) VALUES ($1, 1)
        ON CONFLICT (user_id) DO UPDATE SET
            attempts = CASE
                WHEN family_join_attempts.window_started_at <= now() - interval '15 minutes'
                THEN 1 ELSE family_join_attempts.attempts + 1 END,
            window_started_at = CASE
                WHEN family_join_attempts.window_started_at <= now() - interval '15 minutes'
                THEN now() ELSE family_join_attempts.window_started_at END
        WHERE family_join_attempts.attempts < 10
           OR family_join_attempts.window_started_at <= now() - interval '15 minutes'
        RETURNING attempts
        "#,
    )
    .bind(user)
    .fetch_optional(pool)
    .await
    .map_err(|_| internal())?;

    attempt
        .map(|_| ())
        .ok_or_else(|| error(StatusCode::TOO_MANY_REQUESTS, "invite_rate_limit"))
}

// Consume the invitation and add membership in the same transaction.
pub async fn join(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<Join>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    charge_join_attempt(&pool, user).await?;

    let code = input.code.trim().to_ascii_lowercase();
    if !valid_code(&code) {
        return Err(error(StatusCode::NOT_FOUND, "invalid_invite"));
    }

    let mut tx = pool.begin().await.map_err(|_| internal())?;
    let id: Uuid = sqlx::query_scalar(
        "DELETE FROM family_invites WHERE code=$1 AND expires_at>now() RETURNING family_id",
    )
    .bind(code)
    .fetch_optional(&mut *tx)
    .await
    .map_err(|_| internal())?
    .ok_or_else(|| error(StatusCode::NOT_FOUND, "invalid_invite"))?;
    let result = sqlx::query(
        "INSERT INTO family_members(family_id,user_id) VALUES ($1,$2) ON CONFLICT DO NOTHING",
    )
    .bind(id)
    .bind(user)
    .execute(&mut *tx)
    .await
    .map_err(|_| internal())?;
    if result.rows_affected() == 0 {
        return Err(error(StatusCode::CONFLICT, "already_member"));
    }
    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn leave(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let result = sqlx::query(
        r#"
            DELETE
            FROM family_members m USING families f
            WHERE m.family_id = f.id AND f.id = $1
            AND m.user_id = $2 AND f.owner_id <> $2
        "#,
    )
    .bind(id)
    .bind(user)
    .execute(&pool)
    .await
    .map_err(|_| internal())?;
    if result.rows_affected() == 0 {
        return Err(error(StatusCode::FORBIDDEN, "forbidden"));
    }
    Ok(StatusCode::NO_CONTENT)
}

#[cfg(test)]
mod tests {
    use super::{invite_code, valid_code};

    #[test]
    fn generated_codes_have_six_lowercase_alphanumeric_characters() {
        for _ in 0..256 {
            assert!(valid_code(&invite_code()));
        }
    }

    #[test]
    fn invalid_code_formats_are_rejected() {
        for code in ["abcde", "abcdefg", "abcde-", "ABCDEF", "ábcdef"] {
            assert!(!valid_code(code));
        }
    }
}
