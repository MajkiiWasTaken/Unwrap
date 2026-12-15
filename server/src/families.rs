use crate::auth::{Error, error, internal, user_id};
use axum::{
    Json,
    extract::{Path, State},
    http::{HeaderMap, StatusCode},
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sqlx::PgPool;
use uuid::Uuid;

#[derive(Serialize, sqlx::FromRow)]
struct Member {
    id: Uuid,
    display_name: String,
}

#[derive(Serialize)]
pub struct Family {
    id: Uuid,
    name: String,
    is_owner: bool,
    members: Vec<Member>,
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
            SELECT u.id, u.display_name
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
        families.push(Family {
            id,
            name,
            is_owner: owner == user,
            members,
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

// Only the family owner can create a one-time invitation.
pub async fn invite(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<Json<Value>, Error> {
    let user = user_id(&pool, &headers).await?;
    let code = Uuid::new_v4().simple().to_string();
    let result = sqlx::query(
        r#"
            INSERT INTO family_invites (code, family_id)
            SELECT $1, id
            FROM families
            WHERE id = $2 AND owner_id = $3
        "#,
    )
    .bind(&code)
    .bind(id)
    .bind(user)
    .execute(&pool)
    .await
    .map_err(|_| internal())?;
    if result.rows_affected() == 0 {
        return Err(error(StatusCode::FORBIDDEN, "forbidden"));
    }
    Ok(Json(json!({"code":code})))
}

// Consume the invitation and add membership in the same transaction.
pub async fn join(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<Join>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    let id: Uuid = sqlx::query_scalar(
        "DELETE FROM family_invites WHERE code=$1 AND expires_at>now() RETURNING family_id",
    )
    .bind(input.code.trim().to_ascii_lowercase())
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
