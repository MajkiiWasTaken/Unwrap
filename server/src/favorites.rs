use axum::{
    Json,
    extract::{Path, Query, State},
    http::{HeaderMap, StatusCode},
    response::IntoResponse,
};
use serde::{Deserialize, Serialize};
use sqlx::{PgPool, Postgres, Transaction};
use uuid::Uuid;

use crate::{
    auth::{Error, error, internal, user_id},
    live_catalog::Offer,
    remote_http::public_url,
};

const MAX_PRODUCTS: i64 = 200;
const MAX_MERCHANTS: i64 = 50;
const PAGE_SIZE: usize = 8;

#[derive(Deserialize)]
pub struct ProductInput {
    country: String,
    offer: Offer,
}

#[derive(Deserialize)]
pub struct MerchantInput {
    country: String,
    merchant: String,
}

#[derive(Serialize)]
struct FavoriteProduct {
    id: Uuid,
    country: String,
    offer: Offer,
    latest_price_minor: Option<i64>,
    latest_currency: Option<String>,
    latest_observed_at: Option<String>,
}

#[derive(Serialize, sqlx::FromRow)]
struct FavoriteMerchant {
    id: Uuid,
    country: String,
    merchant: String,
}

#[derive(Serialize)]
struct Favorites {
    products: Vec<FavoriteProduct>,
    merchants: Vec<FavoriteMerchant>,
}

fn valid_country(country: &str) -> bool {
    matches!(country, "cz" | "sk" | "de" | "gb" | "us")
}

fn invalid() -> Error {
    error(StatusCode::BAD_REQUEST, "invalid_favorite")
}

fn limit() -> Error {
    error(StatusCode::CONFLICT, "favorite_limit")
}

fn valid_text(value: &str, max: usize) -> bool {
    !value.trim().is_empty() && value.chars().count() <= max
}

fn valid_optional(value: &Option<String>, max: usize) -> bool {
    value
        .as_ref()
        .is_none_or(|value| value.chars().count() <= max)
}

fn valid_product(input: &ProductInput) -> bool {
    let offer = &input.offer;
    valid_country(&input.country)
        && valid_text(&offer.title, 500)
        && valid_text(&offer.id, 2048)
        && offer.merchant.chars().count() <= 160
        && valid_optional(&offer.brand, 160)
        && valid_optional(&offer.price, 160)
        && valid_optional(&offer.currency, 8)
        && valid_optional(&offer.delivery, 160)
        && offer
            .price_minor
            .is_none_or(|value| (0..=10_000_000_000).contains(&value))
        && public_url(&offer.product_url).is_some()
        && (offer.image_url.is_empty() || public_url(&offer.image_url).is_some())
}

// Serialize additions for each account so concurrent saves cannot bypass limits.
async fn lock_user(tx: &mut Transaction<'_, Postgres>, user: Uuid) -> Result<(), Error> {
    sqlx::query("SELECT id FROM users WHERE id=$1 FOR NO KEY UPDATE")
        .bind(user)
        .execute(&mut **tx)
        .await
        .map_err(|_| internal())?;
    Ok(())
}

pub async fn list(
    State(pool): State<PgPool>,
    headers: HeaderMap,
) -> Result<impl IntoResponse, Error> {
    let user = user_id(&pool, &headers).await?;
    let rows = sqlx::query_as::<
        _,
        (
            Uuid,
            String,
            String,
            Option<i64>,
            Option<String>,
            Option<String>,
        ),
    >(
        r#"
        SELECT f.id, f.country, f.snapshot, latest.price_minor, latest.currency,
            to_char(latest.observed_at AT TIME ZONE 'UTC',
                'YYYY-MM-DD"T"HH24:MI:SS"Z"')
        FROM favorite_products f
        LEFT JOIN LATERAL (
            SELECT price_minor, currency, observed_at FROM favorite_price_points
            WHERE favorite_id=f.id ORDER BY id DESC LIMIT 1
        ) latest ON true
        WHERE f.user_id=$1 ORDER BY f.saved_at DESC,f.id LIMIT 200
        "#,
    )
    .bind(user)
    .fetch_all(&pool)
    .await
    .map_err(|_| internal())?;

    let mut products = Vec::with_capacity(rows.len());
    for (id, country, snapshot, latest_price_minor, latest_currency, latest_observed_at) in rows {
        let offer = serde_json::from_str(&snapshot).map_err(|_| internal())?;
        products.push(FavoriteProduct {
            id,
            country,
            offer,
            latest_price_minor,
            latest_currency,
            latest_observed_at,
        });
    }
    let merchants = sqlx::query_as::<_, FavoriteMerchant>(
        "SELECT id,country,merchant FROM favorite_merchants WHERE user_id=$1
         ORDER BY saved_at DESC,id LIMIT 50",
    )
    .bind(user)
    .fetch_all(&pool)
    .await
    .map_err(|_| internal())?;

    Ok((
        [("cache-control", "private, no-store")],
        Json(Favorites {
            products,
            merchants,
        }),
    ))
}

pub async fn save_product(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<ProductInput>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    if !valid_product(&input) {
        return Err(invalid());
    }
    let snapshot = serde_json::to_string(&input.offer).map_err(|_| invalid())?;
    if snapshot.len() > 16384 {
        return Err(invalid());
    }
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    lock_user(&mut tx, user).await?;
    let existing: bool = sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM favorite_products WHERE user_id=$1 AND country=$2 AND product_url=$3)",
    )
    .bind(user)
    .bind(&input.country)
    .bind(&input.offer.product_url)
    .fetch_one(&mut *tx)
    .await
    .map_err(|_| internal())?;
    let count: i64 = sqlx::query_scalar("SELECT count(*) FROM favorite_products WHERE user_id=$1")
        .bind(user)
        .fetch_one(&mut *tx)
        .await
        .map_err(|_| internal())?;
    if !existing && count >= MAX_PRODUCTS {
        return Err(limit());
    }

    sqlx::query(
        "INSERT INTO favorite_products(user_id,country,product_url,snapshot)
         VALUES ($1,$2,$3,$4)
         ON CONFLICT (user_id,country,product_url) DO UPDATE SET snapshot=excluded.snapshot",
    )
    .bind(user)
    .bind(&input.country)
    .bind(&input.offer.product_url)
    .bind(snapshot)
    .execute(&mut *tx)
    .await
    .map_err(|_| internal())?;
    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn save_merchant(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<MerchantInput>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let merchant = input.merchant.trim();
    if !valid_country(&input.country) || !valid_text(merchant, 160) {
        return Err(invalid());
    }
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    lock_user(&mut tx, user).await?;
    let existing: bool = sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM favorite_merchants WHERE user_id=$1 AND country=$2 AND merchant_key=lower($3))",
    )
    .bind(user)
    .bind(&input.country)
    .bind(merchant)
    .fetch_one(&mut *tx)
    .await
    .map_err(|_| internal())?;
    let count: i64 = sqlx::query_scalar("SELECT count(*) FROM favorite_merchants WHERE user_id=$1")
        .bind(user)
        .fetch_one(&mut *tx)
        .await
        .map_err(|_| internal())?;
    if !existing && count >= MAX_MERCHANTS {
        return Err(limit());
    }
    sqlx::query(
        "INSERT INTO favorite_merchants(user_id,country,merchant,merchant_key)
         VALUES ($1,$2,$3,lower($3))
         ON CONFLICT (user_id,country,merchant_key) DO NOTHING",
    )
    .bind(user)
    .bind(&input.country)
    .bind(merchant)
    .execute(&mut *tx)
    .await
    .map_err(|_| internal())?;
    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn remove_product(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let result = sqlx::query("DELETE FROM favorite_products WHERE user_id=$1 AND id=$2")
        .bind(user)
        .bind(id)
        .execute(&pool)
        .await
        .map_err(|_| internal())?;
    if result.rows_affected() != 1 {
        return Err(error(StatusCode::NOT_FOUND, "favorite_not_found"));
    }
    Ok(StatusCode::NO_CONTENT)
}

pub async fn remove_merchant(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let result = sqlx::query("DELETE FROM favorite_merchants WHERE user_id=$1 AND id=$2")
        .bind(user)
        .bind(id)
        .execute(&pool)
        .await
        .map_err(|_| internal())?;
    if result.rows_affected() != 1 {
        return Err(error(StatusCode::NOT_FOUND, "favorite_not_found"));
    }
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct MerchantSearch {
    merchant: String,
    country: String,
    #[serde(default)]
    q: String,
    #[serde(default)]
    page: u32,
}

#[derive(Serialize)]
struct ShopPage {
    products: Vec<Offer>,
    has_more: bool,
}

/// Shop filtering is exact and country-specific; it does not depend on
/// Meilisearch filter settings or include similarly named shops.
pub async fn shop_offers(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Query(input): Query<MerchantSearch>,
) -> Result<impl IntoResponse, Error> {
    user_id(&pool, &headers).await?;
    let merchant = input.merchant.trim();
    if !valid_country(&input.country)
        || !valid_text(merchant, 160)
        || input.q.chars().count() > 160
        || input.page > 1249
    {
        return Err(invalid());
    }
    let mut products = sqlx::query_as::<_, Offer>(
        r#"
        SELECT id,title,merchant,brand,NULL::text AS price,price_minor,currency,
               image_url,product_url,delivery
        FROM merchant_offers
        WHERE country=$1 AND lower(merchant)=lower($2)
          AND NOT EXISTS (
              SELECT 1 FROM regexp_split_to_table(lower($3), '[[:space:]]+') AS terms(term)
              WHERE term <> '' AND position(term IN lower(
                  title || ' ' || coalesce(brand,'') || ' ' || category
              )) = 0
          )
        ORDER BY id
        LIMIT $4 OFFSET $5
        "#,
    )
    .bind(input.country)
    .bind(merchant)
    .bind(input.q.trim())
    .bind((PAGE_SIZE + 1) as i64)
    .bind(i64::from(input.page) * PAGE_SIZE as i64)
    .fetch_all(&pool)
    .await
    .map_err(|_| internal())?;
    let has_more = products.len() > PAGE_SIZE && input.page < 1249;
    products.truncate(PAGE_SIZE);
    Ok(Json(ShopPage { products, has_more }))
}

#[derive(Serialize, sqlx::FromRow)]
struct PricePoint {
    price_minor: i64,
    currency: String,
    observed_at: String,
}

/// A bookmark's history is private and limited to the last 180 changes.
pub async fn price_history(
    State(pool): State<PgPool>,
    Path(id): Path<Uuid>,
    headers: HeaderMap,
) -> Result<impl IntoResponse, Error> {
    let user = user_id(&pool, &headers).await?;
    let owned: bool = sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM favorite_products WHERE id=$1 AND user_id=$2)",
    )
    .bind(id)
    .bind(user)
    .fetch_one(&pool)
    .await
    .map_err(|_| internal())?;
    if !owned {
        return Err(error(StatusCode::NOT_FOUND, "favorite_not_found"));
    }
    let mut points = sqlx::query_as::<_, PricePoint>(
        r#"
        SELECT p.price_minor,p.currency,
            to_char(p.observed_at AT TIME ZONE 'UTC',
                'YYYY-MM-DD"T"HH24:MI:SS"Z"') AS observed_at
        FROM favorite_price_points p
        JOIN favorite_products f ON f.id=p.favorite_id
        WHERE f.id=$1 AND f.user_id=$2
        ORDER BY p.id DESC LIMIT 180
        "#,
    )
    .bind(id)
    .bind(user)
    .fetch_all(&pool)
    .await
    .map_err(|_| internal())?;
    points.reverse();
    Ok(([("cache-control", "private, no-store")], Json(points)))
}
