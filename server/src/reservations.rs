use axum::{
    Json,
    extract::{Path, State},
    http::{HeaderMap, StatusCode},
};
use serde::Serialize;
use sqlx::{PgPool, Postgres, Transaction};
use uuid::Uuid;

use crate::auth::{Error, error, internal, user_id};

/// The only reservation information that is sent to eligible gift buyers.
/// A recipient receives no reservation object at all.
#[derive(Serialize, sqlx::FromRow)]
pub(crate) struct Reservation {
    state: String,
    is_mine: bool,
}

pub(crate) async fn visible_to(
    tx: &mut Transaction<'_, Postgres>,
    wish: Uuid,
    user: Uuid,
) -> Result<Option<Reservation>, Error> {
    sqlx::query_as::<_, Reservation>(
        r#"
        SELECT
            CASE
                WHEN r.wish_id IS NULL THEN 'available'
                WHEN r.purchased THEN 'purchased'
                ELSE 'reserved'
            END AS state,
            COALESCE(r.buyer_id = $2, false) AS is_mine
        FROM gift_reservation_access eligible
        LEFT JOIN gift_reservations r
            ON r.wish_id = eligible.wish_id
            AND EXISTS (
                SELECT 1 FROM gift_reservation_access buyer
                WHERE buyer.wish_id=r.wish_id AND buyer.user_id=r.buyer_id
            )
        WHERE eligible.wish_id = $1 AND eligible.user_id = $2
        "#,
    )
    .bind(wish)
    .bind(user)
    .fetch_optional(&mut **tx)
    .await
    .map_err(|_| internal())
}

fn unavailable() -> Error {
    error(StatusCode::NOT_FOUND, "wish_not_found")
}

fn conflict() -> Error {
    error(StatusCode::CONFLICT, "reservation_conflict")
}

async fn eligible_family(
    tx: &mut Transaction<'_, Postgres>,
    wish: Uuid,
    user: Uuid,
) -> Result<Uuid, Error> {
    sqlx::query_scalar(
        r#"
        SELECT family_id
        FROM gift_reservation_access
        WHERE wish_id = $1 AND user_id = $2
        "#,
    )
    .bind(wish)
    .bind(user)
    .fetch_optional(&mut **tx)
    .await
    .map_err(|_| internal())?
    .ok_or_else(unavailable)
}

/// Serialize changes for the same wish, then check access in a fresh query.
/// Recipients and outsiders get the same response regardless of reservation state.
async fn lock_eligible_wish(
    tx: &mut Transaction<'_, Postgres>,
    wish: Uuid,
    user: Uuid,
) -> Result<Uuid, Error> {
    // Reject unauthorized users before acquiring a lock on the wish.
    eligible_family(tx, wish, user).await?;

    let locked: Option<Uuid> = sqlx::query_scalar("SELECT id FROM wishes WHERE id = $1 FOR UPDATE")
        .bind(wish)
        .fetch_optional(&mut **tx)
        .await
        .map_err(|_| internal())?;

    if locked.is_none() {
        return Err(unavailable());
    }

    // Hold the relevant memberships until commit. A concurrent leave cannot
    // remove access between this check and the reservation write.
    let family = eligible_family(tx, wish, user).await?;
    let members: Vec<Uuid> = sqlx::query_scalar(
        "SELECT m.user_id FROM family_members m JOIN wishes w ON w.id=$1
         WHERE m.family_id=$2 AND m.user_id IN ($3,w.creator_id)
         ORDER BY m.user_id FOR KEY SHARE OF m",
    )
    .bind(wish)
    .bind(family)
    .bind(user)
    .fetch_all(&mut **tx)
    .await
    .map_err(|_| internal())?;
    if members.len() != 2 {
        return Err(unavailable());
    }
    eligible_family(tx, wish, user).await?;
    Ok(family)
}

pub async fn reserve(
    State(pool): State<PgPool>,
    Path(wish): Path<Uuid>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    let family = lock_eligible_wish(&mut tx, wish, user).await?;

    // Remove any stale claim left by concurrent membership changes.
    sqlx::query(
        "DELETE FROM gift_reservations g WHERE g.wish_id=$1 AND NOT EXISTS (
            SELECT 1 FROM gift_reservation_access a
            WHERE a.wish_id=g.wish_id AND a.user_id=g.buyer_id
        )",
    )
    .bind(wish)
    .execute(&mut *tx)
    .await
    .map_err(|_| internal())?;

    // The primary key prevents two buyers from claiming the same wish.
    let result = sqlx::query(
        r#"
        INSERT INTO gift_reservations (wish_id, family_id, buyer_id)
        VALUES ($1, $2, $3)
        ON CONFLICT (wish_id) DO NOTHING
        "#,
    )
    .bind(wish)
    .bind(family)
    .bind(user)
    .execute(&mut *tx)
    .await
    .map_err(|_| internal())?;

    if result.rows_affected() == 0 {
        return Err(conflict());
    }

    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::CREATED)
}

#[derive(serde::Deserialize)]
pub struct Purchase {
    purchased: bool,
}

pub async fn mark_purchased(
    State(pool): State<PgPool>,
    Path(wish): Path<Uuid>,
    headers: HeaderMap,
    Json(input): Json<Purchase>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    lock_eligible_wish(&mut tx, wish, user).await?;

    // Only the buyer can change their own purchase status.
    let result = sqlx::query(
        r#"
        UPDATE gift_reservations
        SET purchased = $3
        WHERE wish_id = $1 AND buyer_id = $2
        "#,
    )
    .bind(wish)
    .bind(user)
    .bind(input.purchased)
    .execute(&mut *tx)
    .await
    .map_err(|_| internal())?;

    if result.rows_affected() == 0 {
        return Err(conflict());
    }

    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn cancel(
    State(pool): State<PgPool>,
    Path(wish): Path<Uuid>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    lock_eligible_wish(&mut tx, wish, user).await?;

    let result = sqlx::query(
        r#"
        DELETE FROM gift_reservations
        WHERE wish_id = $1 AND buyer_id = $2
            AND NOT purchased
        "#,
    )
    .bind(wish)
    .bind(user)
    .execute(&mut *tx)
    .await
    .map_err(|_| internal())?;

    if result.rows_affected() == 0 {
        return Err(conflict());
    }

    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}
