use std::collections::HashMap;

use axum::{
    Json,
    extract::State,
    http::{HeaderMap, StatusCode},
};
use serde::Deserialize;
use sqlx::PgPool;
use uuid::Uuid;

use crate::auth::{Error, error, internal, user_id, verify_password};

#[derive(Deserialize)]
pub struct DeleteAccount {
    password: String,
    #[serde(default)]
    successors: HashMap<Uuid, Uuid>,
}

fn invalid_successor() -> Error {
    error(StatusCode::CONFLICT, "family_successor_required")
}

/// Delete the full account only after password confirmation. Shared families
/// retain their other members and wishes; the departing owner explicitly
/// chooses a successor for each nonempty family.
pub async fn remove(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<DeleteAccount>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    if input.password.is_empty() || input.password.len() > 1024 {
        return Err(error(StatusCode::BAD_REQUEST, "invalid_input"));
    }
    let hash: String = sqlx::query_scalar("SELECT password_hash FROM users WHERE id=$1")
        .bind(user)
        .fetch_optional(&pool)
        .await
        .map_err(|_| internal())?
        .ok_or_else(|| error(StatusCode::UNAUTHORIZED, "invalid_credentials"))?;
    verify_password(&pool, user, hash.clone(), input.password).await?;

    let mut tx = pool.begin().await.map_err(|_| internal())?;

    // Serialize deletion with new references to the account and with joins
    // to owned families. No ownership changes survive a failed deletion.
    let current_hash: Option<String> =
        sqlx::query_scalar("SELECT password_hash FROM users WHERE id=$1 FOR UPDATE")
            .bind(user)
            .fetch_optional(&mut *tx)
            .await
            .map_err(|_| internal())?;
    if current_hash.as_deref() != Some(hash.as_str()) {
        return Err(error(StatusCode::UNAUTHORIZED, "invalid_credentials"));
    }

    let families: Vec<Uuid> =
        sqlx::query_scalar("SELECT id FROM families WHERE owner_id=$1 ORDER BY id FOR UPDATE")
            .bind(user)
            .fetch_all(&mut *tx)
            .await
            .map_err(|_| internal())?;

    for family in families {
        let members: Vec<Uuid> = sqlx::query_scalar(
            "SELECT user_id FROM family_members
             WHERE family_id=$1 AND user_id<>$2
             ORDER BY user_id FOR KEY SHARE",
        )
        .bind(family)
        .bind(user)
        .fetch_all(&mut *tx)
        .await
        .map_err(|_| internal())?;

        if members.is_empty() {
            sqlx::query("DELETE FROM families WHERE id=$1")
                .bind(family)
                .execute(&mut *tx)
                .await
                .map_err(|_| internal())?;
            continue;
        }

        let successor = input
            .successors
            .get(&family)
            .ok_or_else(invalid_successor)?;
        if !members.contains(successor) {
            return Err(invalid_successor());
        }

        sqlx::query("UPDATE families SET owner_id=$2 WHERE id=$1")
            .bind(family)
            .bind(successor)
            .execute(&mut *tx)
            .await
            .map_err(|_| internal())?;

        // Invitations created by the departing owner must not stay valid.
        sqlx::query("DELETE FROM family_invites WHERE family_id=$1")
            .bind(family)
            .execute(&mut *tx)
            .await
            .map_err(|_| internal())?;
    }

    // Events contain user-entered content. Deleting an event detaches any
    // remaining wishes assigned to it via the existing event foreign key.
    sqlx::query("DELETE FROM family_events WHERE creator_id=$1")
        .bind(user)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;

    // Account cascades remove sessions, wishes and photos, shared-recipient
    // entries, reservations, favorites, price histories and notifications.
    sqlx::query("DELETE FROM users WHERE id=$1")
        .bind(user)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;

    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}

/// Same-origin account deletion resource for users without the installed app.
/// No cookies, tracking or persistent browser storage are used.
pub async fn delete_page() -> impl axum::response::IntoResponse {
    (
        [
            ("content-type", "text/html; charset=utf-8"),
            ("cache-control", "no-store"),
            ("x-content-type-options", "nosniff"),
            ("referrer-policy", "no-referrer"),
            (
                "content-security-policy",
                "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
            ),
        ],
        include_str!("../web/delete_account.html"),
    )
}

pub async fn delete_style() -> impl axum::response::IntoResponse {
    (
        [
            ("content-type", "text/css; charset=utf-8"),
            ("x-content-type-options", "nosniff"),
        ],
        include_str!("../web/delete_account.css"),
    )
}

pub async fn delete_script() -> impl axum::response::IntoResponse {
    (
        [
            ("content-type", "text/javascript; charset=utf-8"),
            ("x-content-type-options", "nosniff"),
        ],
        include_str!("../web/delete_account.js"),
    )
}
