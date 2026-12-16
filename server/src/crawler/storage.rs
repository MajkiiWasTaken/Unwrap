use sha2::{Digest, Sha256};
use sqlx::PgPool;

use super::{config::Source, product::Product, url_policy};

pub fn offer_id(source_id: &str, url: &str) -> String {
    hex::encode(Sha256::digest(format!("{source_id}:{url}").as_bytes()))
}

pub async fn enqueue(
    pool: &PgPool,
    source_id: &str,
    kind: &str,
    urls: &[String],
    origin_sitemap: Option<&str>,
) -> Result<(), sqlx::Error> {
    for chunk in urls.chunks(1000) {
        let priorities: Vec<i16> = chunk
            .iter()
            .map(|value| {
                if kind != "product" {
                    return 0;
                }
                reqwest::Url::parse(value)
                    .map(|url| url_policy::priority(source_id, &url))
                    .unwrap_or(0)
            })
            .collect();

        sqlx::query(
            "INSERT INTO catalog_crawl_queue(source_id, url, kind, priority, origin_sitemap)
             SELECT $1, candidate, $3, weight, $5
             FROM unnest($2::text[], $4::smallint[]) AS t(candidate, weight)
             ON CONFLICT (source_id, url) DO UPDATE
             SET origin_sitemap = EXCLUDED.origin_sitemap
             WHERE catalog_crawl_queue.origin_sitemap IS NULL
               AND EXCLUDED.origin_sitemap IS NOT NULL",
        )
        .bind(source_id)
        .bind(chunk)
        .bind(kind)
        .bind(priorities)
        .bind(origin_sitemap)
        .execute(pool)
        .await?;
    }
    Ok(())
}

async fn next_kind(
    pool: &PgPool,
    source_id: &str,
    kind: &str,
) -> Result<Option<(String, String)>, sqlx::Error> {
    sqlx::query_as(
        "SELECT url, kind FROM catalog_crawl_queue
         WHERE source_id = $1 AND kind = $2 AND next_due <= now()
         ORDER BY priority DESC, next_due, url LIMIT 1",
    )
    .bind(source_id)
    .bind(kind)
    .fetch_optional(pool)
    .await
}

pub async fn next(
    pool: &PgPool,
    source_id: &str,
    prefer_sitemap: bool,
) -> Result<Option<(String, String)>, sqlx::Error> {
    let (first, second) = if prefer_sitemap {
        ("sitemap", "product")
    } else {
        ("product", "sitemap")
    };
    if let Some(item) = next_kind(pool, source_id, first).await? {
        return Ok(Some(item));
    }
    next_kind(pool, source_id, second).await
}

pub async fn discard(pool: &PgPool, source_id: &str, url: &str) -> Result<(), sqlx::Error> {
    sqlx::query("DELETE FROM catalog_crawl_queue WHERE source_id = $1 AND url = $2")
        .bind(source_id)
        .bind(url)
        .execute(pool)
        .await?;
    Ok(())
}

pub async fn postpone(
    pool: &PgPool,
    source_id: &str,
    url: &str,
    hours: i32,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "UPDATE catalog_crawl_queue SET next_due = now() + make_interval(hours => $3)
         WHERE source_id = $1 AND url = $2",
    )
    .bind(source_id)
    .bind(url)
    .bind(hours)
    .execute(pool)
    .await?;
    Ok(())
}

pub async fn cooling_down(pool: &PgPool, source_id: &str) -> Result<bool, sqlx::Error> {
    sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM catalog_crawl_cooldowns
         WHERE source_id = $1 AND blocked_until > now())",
    )
    .bind(source_id)
    .fetch_one(pool)
    .await
}

pub async fn cooldown(pool: &PgPool, source_id: &str) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT INTO catalog_crawl_cooldowns(source_id, blocked_until)
         VALUES ($1, now() + interval '24 hours')
         ON CONFLICT (source_id) DO UPDATE SET blocked_until = EXCLUDED.blocked_until",
    )
    .bind(source_id)
    .execute(pool)
    .await?;
    Ok(())
}

pub async fn save(
    pool: &PgPool,
    source: &Source,
    url: &str,
    product: Product,
) -> Result<(), sqlx::Error> {
    let source_id = source.source_id();
    sqlx::query(
        "INSERT INTO merchant_offers
         (id, source_id, merchant, title, brand, category, country, currency,
          price_minor, image_url, product_url, delivery)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
         ON CONFLICT (id) DO UPDATE SET
          title = EXCLUDED.title, brand = EXCLUDED.brand, category = EXCLUDED.category,
          merchant = EXCLUDED.merchant, country = EXCLUDED.country,
          currency = EXCLUDED.currency, price_minor = EXCLUDED.price_minor,
          image_url = EXCLUDED.image_url, delivery = EXCLUDED.delivery, refreshed_at = now()",
    )
    .bind(offer_id(&source_id, url))
    .bind(source_id)
    .bind(&source.merchant)
    .bind(product.title)
    .bind(product.brand)
    .bind(product.category)
    .bind(&source.country)
    .bind(product.currency)
    .bind(product.price_minor)
    .bind(product.image_url)
    .bind(url)
    .bind(product.availability)
    .execute(pool)
    .await?;
    Ok(())
}

pub async fn remove(pool: &PgPool, source_id: &str, url: &str) -> Result<(), sqlx::Error> {
    sqlx::query("DELETE FROM merchant_offers WHERE id = $1 AND source_id = $2")
        .bind(offer_id(source_id, url))
        .bind(source_id)
        .execute(pool)
        .await?;
    Ok(())
}

pub async fn counts(pool: &PgPool, source_id: &str) -> Result<(i64, i64, i64), sqlx::Error> {
    sqlx::query_as(
        "SELECT
            count(*) FILTER (WHERE kind = 'product'),
            count(*) FILTER (WHERE kind = 'product' AND next_due <= now()),
            (SELECT count(*) FROM merchant_offers WHERE source_id = $1)
         FROM catalog_crawl_queue WHERE source_id = $1",
    )
    .bind(source_id)
    .fetch_one(pool)
    .await
}
