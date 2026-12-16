use axum::{Json, extract::State, http::HeaderMap};
use serde::Serialize;
use sqlx::PgPool;

use crate::auth::{Error, internal, user_id};

#[derive(Serialize, sqlx::FromRow)]
pub struct DashboardSummary {
    wish_count: i64,
    family_count: i64,
    reserved_count: i64,
    pending_count: i64,
    recent_titles: Vec<String>,
}

/// Count only personal wishes, memberships, received invitations and the
/// current user's own purchase reservations. Never expose a gift's buyer
/// or reservation state to its recipient.
pub async fn summary(
    State(pool): State<PgPool>,
    headers: HeaderMap,
) -> Result<impl axum::response::IntoResponse, Error> {
    let user = user_id(&pool, &headers).await?;
    let summary = sqlx::query_as::<_, DashboardSummary>(
        r#"
        WITH my_wishes AS (
            SELECT w.id, w.title, w.created_at, w.creator_id
            FROM wishes w
            WHERE (w.family_id IS NULL AND w.creator_id = $1)
               OR (
                    w.family_id IS NOT NULL
                    AND EXISTS (
                        SELECT 1 FROM family_members
                        WHERE family_id = w.family_id AND user_id = $1
                    )
                    AND EXISTS (
                        SELECT 1 FROM family_members
                        WHERE family_id = w.family_id AND user_id = w.creator_id
                    )
                    AND (
                        w.creator_id = $1 OR EXISTS (
                            SELECT 1 FROM wish_recipients
                            WHERE wish_id = w.id AND user_id = $1
                        )
                    )
               )
        )
        SELECT
            (SELECT count(*) FROM my_wishes) AS wish_count,
            (SELECT count(*) FROM family_members WHERE user_id = $1) AS family_count,
            (SELECT count(*) FROM gift_reservations g
                JOIN gift_reservation_access a ON a.wish_id = g.wish_id
                    AND a.family_id = g.family_id AND a.user_id = $1
                WHERE g.buyer_id = $1) AS reserved_count,
            (SELECT count(*) FROM my_wishes w
                JOIN wish_recipients r ON r.wish_id = w.id
                WHERE r.user_id = $1 AND NOT r.accepted) AS pending_count,
            ARRAY(SELECT title FROM my_wishes ORDER BY created_at DESC, id LIMIT 3)
                AS recent_titles
        "#,
    )
    .bind(user)
    .fetch_one(&pool)
    .await
    .map_err(|_| internal())?;
    Ok((
        [(axum::http::header::CACHE_CONTROL, "private, no-store")],
        Json(summary),
    ))
}
