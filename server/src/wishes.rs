use crate::auth::{Error, error, internal, user_id};
use crate::reservations::{self, Reservation};
use axum::{
    Json,
    extract::{Path, State},
    http::{HeaderMap, StatusCode},
};
use base64::{Engine as _, engine::general_purpose::STANDARD};
use serde::{Deserialize, Serialize};
use sqlx::PgPool;
use uuid::Uuid;

#[derive(Deserialize)]
pub struct Input {
    title: String,
    note: String,
    product_url: String,
    #[serde(default)]
    photo: Option<String>,
    #[serde(default)]
    remove_photo: bool,
    #[serde(default)]
    image_url: String,
    price_minor: Option<i64>,
    currency: String,
    #[serde(default)]
    public_shared: bool,
    family_id: Option<Uuid>,
    event_id: Option<Uuid>,
    recipients: Vec<Uuid>,
}

#[derive(Serialize, sqlx::FromRow)]
struct Recipient {
    id: Uuid,
    display_name: String,
    accepted: bool,
}

#[derive(Serialize, sqlx::FromRow)]
struct Wish {
    id: Uuid,
    creator_id: Uuid,
    public_shared: bool,
    family_id: Option<Uuid>,
    event_id: Option<Uuid>,
    title: String,
    note: String,
    product_url: String,
    image_url: String,
    price_minor: Option<i64>,
    currency: String,
    has_photo: bool,
    can_edit: bool,
    pending_for_me: bool,
    #[sqlx(skip)]
    recipients: Vec<Recipient>,
    #[sqlx(skip)]
    #[serde(skip_serializing_if = "Option::is_none")]
    reservation: Option<Reservation>,
}

fn invalid() -> Error {
    error(StatusCode::BAD_REQUEST, "invalid_wish")
}

fn missing() -> Error {
    error(StatusCode::NOT_FOUND, "wish_not_found")
}

fn valid_url(s: &str) -> bool {
    s.is_empty()
        || (s.len() <= 2048
            && (s.starts_with("https://") || s.starts_with("http://"))
            && !s.chars().any(char::is_whitespace))
}

// Pending shared wishes are visible only to the creator and invited recipients.
pub async fn list(
    State(pool): State<PgPool>,
    headers: HeaderMap,
) -> Result<impl axum::response::IntoResponse, Error> {
    let user = user_id(&pool, &headers).await?;
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    sqlx::query("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY")
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;
    let mut wishes = sqlx::query_as::<_, Wish>(
        r#"
        SELECT w.id,w.creator_id,w.public_shared,w.family_id,w.event_id,w.title,w.note,w.product_url,w.image_url,
               w.price_minor,w.currency,(w.photo IS NOT NULL) AS has_photo,w.creator_id=$1 AS can_edit,
               EXISTS(SELECT 1 FROM wish_recipients r WHERE r.wish_id=w.id AND r.user_id=$1 AND NOT r.accepted) AS pending_for_me
        FROM wishes w WHERE
        (w.family_id IS NULL AND w.creator_id=$1) OR
        (EXISTS(
            SELECT 1 FROM wish_family_access a
            JOIN family_members m ON m.family_id=a.family_id
            WHERE a.wish_id=w.id AND m.user_id=$1
         )
         AND (w.creator_id=$1 OR EXISTS(SELECT 1 FROM wish_recipients r WHERE r.wish_id=w.id AND r.user_id=$1)
          OR NOT EXISTS(SELECT 1 FROM wish_recipients r WHERE r.wish_id=w.id AND NOT r.accepted)))
        ORDER BY w.created_at DESC, w.id
    "#
    )
        .bind(user)
        .fetch_all(&mut *tx)
        .await
        .map_err(|_| internal())?;
    for wish in &mut wishes {
        wish.recipients = sqlx::query_as::<_, Recipient>(
            r#"
            SELECT u.id, u.display_name, r.accepted
            FROM wish_recipients r
            JOIN users u
            ON u.id = r.user_id
            WHERE r.wish_id = $1
            ORDER BY u.display_name
        "#,
        )
        .bind(wish.id)
        .fetch_all(&mut *tx)
        .await
        .map_err(|_| internal())?;

        // Missing access means missing JSON field, not a hidden UI badge.
        wish.reservation = reservations::visible_to(&mut tx, wish.id, user).await?;
    }
    tx.commit().await.map_err(|_| internal())?;
    Ok((
        [(axum::http::header::CACHE_CONTROL, "private, no-store")],
        Json(serde_json::json!({
            "user_id": user,
            "wishes": wishes
        })),
    ))
}

// Validate content and membership before writing the wish and its recipients atomically.
async fn write(
    pool: PgPool,
    user: Uuid,
    id: Option<Uuid>,
    input: Input,
) -> Result<StatusCode, Error> {
    // Joint wishes and family occasions retain their explicit family context.
    if input.public_shared && (input.family_id.is_some() || input.event_id.is_some()) {
        return Err(invalid());
    }
    let title = input.title.trim();
    if title.is_empty()
        || title.chars().count() > 160
        || input.note.chars().count() > 2000
        || !valid_url(&input.product_url)
        || (!input.image_url.is_empty() && !crate::live_catalog::trusted_image(&input.image_url))
        || !matches!(input.currency.as_str(), "CZK" | "EUR" | "USD" | "GBP")
        || input
            .price_minor
            .is_some_and(|p| !(0..=10_000_000_000).contains(&p))
        || input.recipients.len() > 30
    {
        return Err(invalid());
    }
    let photo = match input.photo.as_deref() {
        Some(encoded) => {
            if encoded.len() > 2_800_000 || input.remove_photo {
                return Err(invalid());
            }
            let bytes = STANDARD.decode(encoded).map_err(|_| invalid())?;
            if bytes.len() > 2_000_000 {
                return Err(invalid());
            }
            let mut reader = image::ImageReader::with_format(
                std::io::Cursor::new(&bytes),
                image::ImageFormat::Jpeg,
            );
            let mut limits = image::Limits::default();
            limits.max_image_width = Some(1600);
            limits.max_image_height = Some(1600);
            limits.max_alloc = Some(32 * 1024 * 1024);
            reader.limits(limits);
            reader.decode().map_err(|_| invalid())?;
            Some(bytes)
        }
        None => None,
    };
    let mut recipients = input.recipients;
    recipients.push(user);
    recipients.sort_unstable();
    recipients.dedup();
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    if let Some(family) = input.family_id {
        for recipient in &recipients {
            let exists: Option<i32> = sqlx::query_scalar(
                "SELECT 1 FROM family_members WHERE family_id=$1 AND user_id=$2 FOR KEY SHARE",
            )
            .bind(family)
            .bind(recipient)
            .fetch_optional(&mut *tx)
            .await
            .map_err(|_| internal())?;
            if exists.is_none() {
                return Err(error(StatusCode::FORBIDDEN, "forbidden"));
            }
        }
    } else if recipients.len() != 1 {
        return Err(invalid());
    }
    if let Some(event) = input.event_id {
        let Some(family) = input.family_id else {
            return Err(invalid());
        };
        let found: Option<Uuid> = sqlx::query_scalar(
            "SELECT id FROM family_events WHERE id=$1 AND family_id=$2 FOR KEY SHARE",
        )
        .bind(event)
        .bind(family)
        .fetch_optional(&mut *tx)
        .await
        .map_err(|_| internal())?;
        if found.is_none() {
            return Err(invalid());
        }
    }

    let wish_id = id.unwrap_or_else(Uuid::new_v4);
    if id.is_some() {
        let owner: Option<Uuid> =
            sqlx::query_scalar("SELECT creator_id FROM wishes WHERE id=$1 FOR UPDATE")
                .bind(wish_id)
                .fetch_optional(&mut *tx)
                .await
                .map_err(|_| internal())?;
        if owner != Some(user) {
            return Err(missing());
        }
        sqlx::query(
            r#"
            UPDATE wishes
            SET family_id = $2,
                title = $3,
                note = $4,
                product_url = $5,
                photo = CASE
                    WHEN $9 THEN NULL
                    ELSE COALESCE($6, photo)
                END,
                image_url = CASE
                    WHEN $9 OR $6 IS NOT NULL THEN ''
                    ELSE image_url
                END,
                price_minor = $7,
                currency = $8,
                event_id = $10,
                public_shared = $11
            WHERE id = $1
        "#,
        )
        .bind(wish_id)
        .bind(input.family_id)
        .bind(title)
        .bind(&input.note)
        .bind(&input.product_url)
        .bind(photo.as_deref())
        .bind(input.price_minor)
        .bind(&input.currency)
        .bind(input.remove_photo)
        .bind(input.event_id)
        .bind(input.public_shared)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;
        // Material edits require the other recipients to confirm again.
        sqlx::query("DELETE FROM wish_recipients WHERE wish_id=$1")
            .bind(wish_id)
            .execute(&mut *tx)
            .await
            .map_err(|_| internal())?;
    } else {
        sqlx::query(
            r#"
            INSERT INTO wishes (id, creator_id, family_id, title, note, product_url,
                photo, price_minor, currency, image_url, event_id, public_shared)
            VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
        "#,
        )
        .bind(wish_id)
        .bind(user)
        .bind(input.family_id)
        .bind(title)
        .bind(&input.note)
        .bind(&input.product_url)
        .bind(photo.as_deref())
        .bind(input.price_minor)
        .bind(&input.currency)
        .bind(if photo.is_some() || input.remove_photo {
            ""
        } else {
            input.image_url.as_str()
        })
        .bind(input.event_id)
        .bind(input.public_shared)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;
    }
    // A buyer who becomes a recipient can no longer hold a reservation.
    // Other reservations survive edits, preventing accidental duplicate gifts.
    sqlx::query("DELETE FROM gift_reservations WHERE wish_id = $1 AND buyer_id = ANY($2)")
        .bind(wish_id)
        .bind(&recipients[..])
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;

    for recipient in recipients {
        sqlx::query("INSERT INTO wish_recipients(wish_id,user_id,accepted) VALUES($1,$2,$3)")
            .bind(wish_id)
            .bind(recipient)
            .bind(recipient == user)
            .execute(&mut *tx)
            .await
            .map_err(|_| internal())?;
    }
    crate::notifications::sync_wish(&mut tx, wish_id, true).await?;
    tx.commit().await.map_err(|_| internal())?;
    if id.is_some() {
        Ok(StatusCode::NO_CONTENT)
    } else {
        Ok(StatusCode::CREATED)
    }
}

pub async fn create(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<Input>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    write(pool, user, None, input).await
}
pub async fn update(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
    Json(input): Json<Input>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    write(pool, user, Some(id), input).await
}
pub async fn remove(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let result = sqlx::query("DELETE FROM wishes WHERE id=$1 AND creator_id=$2")
        .bind(id)
        .bind(user)
        .execute(&pool)
        .await
        .map_err(|_| internal())?;
    if result.rows_affected() == 0 {
        return Err(missing());
    }
    Ok(StatusCode::NO_CONTENT)
}
#[derive(Deserialize)]
pub struct Decision {
    accept: bool,
}
// Only the invited recipient can accept or decline their own pending invitation.
pub async fn decide(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
    Json(input): Json<Decision>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    let allowed: Option<Uuid> = sqlx::query_scalar(
        r#"
            SELECT w.id
            FROM wishes w
            JOIN wish_recipients r
            ON r.wish_id = w.id
            WHERE w.id = $1 AND r.user_id = $2 AND NOT r.accepted
            AND w.creator_id <> $2 AND EXISTS (
                SELECT 1
                FROM family_members
                WHERE family_id = w.family_id AND user_id = $2)
            AND EXISTS (
                SELECT 1
                FROM family_members
                WHERE family_id = w.family_id AND user_id = w.creator_id)
            FOR UPDATE OF w
        "#,
    )
    .bind(id)
    .bind(user)
    .fetch_optional(&mut *tx)
    .await
    .map_err(|_| internal())?;
    if allowed.is_none() {
        return Err(missing());
    }
    if input.accept {
        sqlx::query("UPDATE wish_recipients SET accepted=true WHERE wish_id=$1 AND user_id=$2")
            .bind(id)
            .bind(user)
            .execute(&mut *tx)
            .await
            .map_err(|_| internal())?;
    } else {
        sqlx::query("DELETE FROM wish_recipients WHERE wish_id=$1 AND user_id=$2")
            .bind(id)
            .bind(user)
            .execute(&mut *tx)
            .await
            .map_err(|_| internal())?;
    }
    crate::notifications::sync_wish(&mut tx, id, false).await?;
    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}

// Apply the same visibility predicate as the wishlist endpoint.
pub async fn photo(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<impl axum::response::IntoResponse, Error> {
    let user = user_id(&pool, &headers).await?;
    let bytes: Option<Vec<u8>> = sqlx::query_scalar(
        r#"
        SELECT w.photo FROM wishes w WHERE w.id=$2 AND w.photo IS NOT NULL AND (
          (w.family_id IS NULL AND w.creator_id=$1) OR
          (EXISTS(
              SELECT 1 FROM wish_family_access a
              JOIN family_members m ON m.family_id=a.family_id
              WHERE a.wish_id=w.id AND m.user_id=$1
           )
           AND (w.creator_id=$1 OR EXISTS(SELECT 1 FROM wish_recipients r WHERE r.wish_id=w.id AND r.user_id=$1)
            OR NOT EXISTS(SELECT 1 FROM wish_recipients r WHERE r.wish_id=w.id AND NOT r.accepted))))
    "#
    )
        .bind(user)
        .bind(id)
        .fetch_optional(&pool)
        .await
        .map_err(|_| internal())?;
    Ok((
        [
            ("content-type", "image/jpeg"),
            ("cache-control", "private, no-store"),
            ("x-content-type-options", "nosniff"),
        ],
        bytes.ok_or_else(missing)?,
    ))
}
