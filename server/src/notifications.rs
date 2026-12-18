use axum::{
    Json,
    extract::{Path, State},
    http::{HeaderMap, StatusCode},
    response::IntoResponse,
};
use serde::{Deserialize, Serialize};
use sqlx::{PgPool, Postgres, Transaction};
use uuid::Uuid;

use crate::auth::{Error, error, internal, user_id};

#[derive(Serialize, Deserialize, sqlx::FromRow)]
pub struct Preferences {
    new_wishes: bool,
    shared_invites: bool,
    birthdays: bool,
}

impl Default for Preferences {
    fn default() -> Self {
        Self {
            new_wishes: true,
            shared_invites: true,
            birthdays: true,
        }
    }
}

#[derive(Serialize, sqlx::FromRow)]
struct Notification {
    id: Uuid,
    kind: String,
    actor_id: Uuid,
    actor_name: String,
    family_id: Option<Uuid>,
    wish_id: Option<Uuid>,
    wish_title: Option<String>,
    occurrence: Option<String>,
    created_at: String,
    is_read: bool,
}

#[derive(Serialize)]
struct Inbox {
    unread_count: i64,
    preferences: Preferences,
    notifications: Vec<Notification>,
}

/// Publish notifications in the same transaction as the wish modification.
/// Pending shared wishes are never announced to non-recipients.
pub async fn sync_wish(
    tx: &mut Transaction<'_, Postgres>,
    wish_id: Uuid,
    reset_invites: bool,
) -> Result<(), Error> {
    sqlx::query(
        "DELETE FROM notifications n USING wishes w
         WHERE n.wish_id=w.id AND w.id=$1 AND n.family_id IS DISTINCT FROM w.family_id",
    )
    .bind(wish_id)
    .execute(&mut **tx)
    .await
    .map_err(|_| internal())?;

    // A material edit creates a fresh invitation for each pending recipient.
    if reset_invites {
        sqlx::query("DELETE FROM notifications WHERE wish_id=$1 AND kind='shared_invite'")
            .bind(wish_id)
            .execute(&mut **tx)
            .await
            .map_err(|_| internal())?;
    }

    sqlx::query(
        r#"
        INSERT INTO notifications(user_id, actor_id, kind, family_id, wish_id)
        SELECT r.user_id, w.creator_id, 'shared_invite', w.family_id, w.id
        FROM wishes w
        JOIN wish_recipients r ON r.wish_id=w.id
        JOIN family_members m ON m.family_id=w.family_id AND m.user_id=r.user_id
        JOIN family_members owner ON owner.family_id=w.family_id AND owner.user_id=w.creator_id
        WHERE w.id=$1 AND NOT r.accepted AND r.user_id<>w.creator_id
        ON CONFLICT (user_id, kind, wish_id) DO NOTHING
        "#,
    )
    .bind(wish_id)
    .execute(&mut **tx)
    .await
    .map_err(|_| internal())?;

    sqlx::query(
        r#"
        INSERT INTO notifications(user_id, actor_id, kind, family_id, wish_id)
        SELECT DISTINCT m.user_id, w.creator_id, 'new_wish', w.family_id, w.id
        FROM wishes w
        JOIN wish_family_access a ON a.wish_id=w.id
        JOIN family_members m ON m.family_id=a.family_id
        WHERE w.id=$1 AND m.user_id<>w.creator_id AND NOT EXISTS (
            SELECT 1 FROM wish_recipients r
            WHERE r.wish_id=w.id AND (r.user_id=m.user_id OR NOT r.accepted)
        )
        ON CONFLICT (user_id,kind,wish_id) DO NOTHING
        "#,
    )
    .bind(wish_id)
    .execute(&mut **tx)
    .await
    .map_err(|_| internal())?;
    Ok(())
}

async fn birthday_reminders(pool: &PgPool, user: Uuid) -> Result<(), Error> {
    sqlx::query(
        r#"
        INSERT INTO notifications(user_id, actor_id, kind, occurrence)
        SELECT DISTINCT $1, actor.user_id, 'birthday',
            next_family_birthday(u.birthday, current_date)
        FROM family_members viewer
        JOIN family_members actor ON actor.family_id=viewer.family_id
        JOIN users u ON u.id=actor.user_id
        WHERE viewer.user_id=$1 AND actor.user_id<>$1 AND u.birthday IS NOT NULL
          AND next_family_birthday(u.birthday,current_date) BETWEEN current_date AND current_date+7
        ON CONFLICT (user_id,kind,actor_id,occurrence) DO NOTHING
        "#,
    )
    .bind(user)
    .execute(pool)
    .await
    .map_err(|_| internal())?;
    Ok(())
}

pub async fn inbox(
    State(pool): State<PgPool>,
    headers: HeaderMap,
) -> Result<impl IntoResponse, Error> {
    let user = user_id(&pool, &headers).await?;
    birthday_reminders(&pool, user).await?;
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    sqlx::query("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY")
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;

    let preferences = sqlx::query_as::<_, Preferences>(
        "SELECT new_wishes,shared_invites,birthdays FROM notification_preferences WHERE user_id=$1",
    )
    .bind(user)
    .fetch_optional(&mut *tx)
    .await
    .map_err(|_| internal())?
    .unwrap_or_default();

    let unread_count: i64 = sqlx::query_scalar(
        "SELECT count(*) FROM visible_notifications WHERE user_id=$1 AND read_at IS NULL",
    )
    .bind(user)
    .fetch_one(&mut *tx)
    .await
    .map_err(|_| internal())?;

    let notifications = sqlx::query_as::<_, Notification>(
        r#"
        SELECT id,kind,actor_id,actor_name,family_id,wish_id,wish_title,
            to_char(occurrence,'YYYY-MM-DD') AS occurrence,
            to_char(created_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"') AS created_at,
            read_at IS NOT NULL AS is_read
        FROM visible_notifications
        WHERE user_id=$1
        ORDER BY (read_at IS NULL) DESC, created_at DESC, id
        LIMIT 50
        "#,
    )
    .bind(user)
    .fetch_all(&mut *tx)
    .await
    .map_err(|_| internal())?;

    tx.commit().await.map_err(|_| internal())?;
    Ok((
        [("cache-control", "private, no-store")],
        Json(Inbox {
            preferences,
            unread_count,
            notifications,
        }),
    ))
}

pub async fn mark_read(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let result = sqlx::query(
        "UPDATE notifications SET read_at=coalesce(read_at,now()) WHERE id=$1 AND user_id=$2",
    )
    .bind(id)
    .bind(user)
    .execute(&pool)
    .await
    .map_err(|_| internal())?;
    if result.rows_affected() != 1 {
        return Err(error(StatusCode::NOT_FOUND, "notification_not_found"));
    }
    Ok(StatusCode::NO_CONTENT)
}

pub async fn mark_all_read(
    State(pool): State<PgPool>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    sqlx::query(
        "UPDATE notifications SET read_at=now() WHERE user_id=$1 AND read_at IS NULL
         AND id IN (SELECT id FROM visible_notifications WHERE user_id=$1)",
    )
    .bind(user)
    .execute(&pool)
    .await
    .map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn settings(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<Preferences>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    sqlx::query(
        r#"
        INSERT INTO notification_preferences(user_id,new_wishes,shared_invites,birthdays)
        VALUES ($1,$2,$3,$4)
        ON CONFLICT (user_id) DO UPDATE SET
            new_wishes=excluded.new_wishes,
            shared_invites=excluded.shared_invites,
            birthdays=excluded.birthdays
        "#,
    )
    .bind(user)
    .bind(input.new_wishes)
    .bind(input.shared_invites)
    .bind(input.birthdays)
    .execute(&pool)
    .await
    .map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}
