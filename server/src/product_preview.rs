use axum::{
    Json,
    extract::{Query, State},
    http::{HeaderMap, StatusCode},
    response::IntoResponse,
};
use scraper::{Html, Selector};
use serde::Deserialize;
use serde_json::Value;
use sha2::{Digest, Sha256};
use sqlx::PgPool;
use tokio::sync::Semaphore;

use crate::{
    auth::{Error, error, user_id},
    live_catalog::Offer,
    remote_http::{download, public_url},
};

static DOWNLOAD_SLOTS: Semaphore = Semaphore::const_new(4);
static IMAGE_SLOTS: Semaphore = Semaphore::const_new(16);

#[derive(Deserialize)]
pub struct ProductUrl {
    url: String,
}

fn unavailable() -> Error {
    error(
        StatusCode::UNPROCESSABLE_ENTITY,
        "catalog_preview_unavailable",
    )
}

fn find_product(value: &Value) -> Option<&Value> {
    match value {
        Value::Array(values) => values.iter().find_map(find_product),
        Value::Object(object) => {
            let is_product = object.get("@type").is_some_and(|kind| {
                kind.as_str() == Some("Product")
                    || kind.as_array().is_some_and(|types| {
                        types.iter().any(|kind| kind.as_str() == Some("Product"))
                    })
            });
            if is_product {
                Some(value)
            } else {
                object.get("@graph").and_then(find_product)
            }
        }
        _ => None,
    }
}

fn first_value(value: &Value) -> &Value {
    value
        .as_array()
        .and_then(|items| items.first())
        .unwrap_or(value)
}

fn string(value: &Value) -> Option<String> {
    value
        .as_str()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

fn meta(html: &Html, property: &str) -> Option<String> {
    let selector = Selector::parse(&format!(
        "meta[property=\"{property}\"], meta[name=\"{property}\"]"
    ))
    .ok()?;
    html.select(&selector)
        .find_map(|element| element.value().attr("content"))
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .map(str::to_owned)
}

fn price_minor(value: &Value, currency: Option<&str>) -> Option<i64> {
    currency?;
    let amount = value
        .as_f64()
        .or_else(|| value.as_str()?.trim().replace(',', ".").parse::<f64>().ok())?;
    if amount.is_finite() && (0.0..=100_000_000.0).contains(&amount) {
        Some((amount * 100.0).round() as i64)
    } else {
        None
    }
}

fn parse_product(page: &str, url: &reqwest::Url) -> Option<Offer> {
    let html = Html::parse_document(page);
    let scripts = Selector::parse("script[type='application/ld+json']").ok()?;
    let product = html
        .select(&scripts)
        .filter_map(|script| serde_json::from_str::<Value>(&script.inner_html()).ok())
        .find_map(|value| find_product(&value).cloned())
        .unwrap_or(Value::Null);

    let title = string(&product["name"]).or_else(|| meta(&html, "og:title"))?;
    let offers = first_value(&product["offers"]);
    let currency = string(&offers["priceCurrency"])
        .or_else(|| meta(&html, "product:price:currency"))
        .map(|code| code.to_ascii_uppercase())
        .filter(|code| matches!(code.as_str(), "CZK" | "EUR" | "GBP" | "USD"));

    let raw_price = if offers["price"].is_null() {
        meta(&html, "product:price:amount")
            .map(Value::String)
            .unwrap_or(Value::Null)
    } else {
        offers["price"].clone()
    };

    let image = first_value(&product["image"]);
    let image_url = string(image)
        .or_else(|| string(&image["url"]))
        .or_else(|| string(&image["contentUrl"]))
        .or_else(|| meta(&html, "og:image"))
        .and_then(|image| url.join(&image).ok())
        .and_then(|image| public_url(image.as_str()))
        .map(|image| image.to_string())
        .unwrap_or_default();

    let brand = string(&product["brand"]).or_else(|| string(&product["brand"]["name"]));
    let merchant =
        meta(&html, "og:site_name").unwrap_or_else(|| url.host_str().unwrap_or("").to_owned());

    Some(Offer {
        id: hex::encode(Sha256::digest(url.as_str().as_bytes())),
        title,
        merchant,
        brand,
        price: None,
        price_minor: price_minor(&raw_price, currency.as_deref()),
        currency,
        image_url,
        product_url: url.to_string(),
        delivery: None,
    })
}

pub async fn preview(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Query(input): Query<ProductUrl>,
) -> Result<Json<Offer>, Error> {
    user_id(&pool, &headers).await?;
    let _slot = DOWNLOAD_SLOTS
        .try_acquire()
        .map_err(|_| error(StatusCode::TOO_MANY_REQUESTS, "catalog_busy"))?;

    let page = download(&input.url, 2 * 1024 * 1024)
        .await
        .map_err(|_| unavailable())?;
    if page.content_type != "text/html" && page.content_type != "application/xhtml+xml" {
        return Err(unavailable());
    }
    let html = String::from_utf8_lossy(&page.bytes);
    let product = parse_product(&html, &page.url).ok_or_else(unavailable)?;
    Ok(Json(product))
}

/// Proxy only raster images, never arbitrary HTML, SVG or other content.
/// Remote URLs are fetched with the same SSRF checks as product previews.
pub async fn image(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Query(input): Query<ProductUrl>,
) -> Result<impl IntoResponse, Error> {
    user_id(&pool, &headers).await?;
    let _slot = tokio::time::timeout(std::time::Duration::from_secs(30), IMAGE_SLOTS.acquire())
        .await
        .map_err(|_| error(StatusCode::TOO_MANY_REQUESTS, "catalog_busy"))?
        .map_err(|_| unavailable())?;

    let image = download(&input.url, 5 * 1024 * 1024)
        .await
        .map_err(|_| unavailable())?;
    let mime = match image.content_type.as_str() {
        "image/jpeg" => "image/jpeg",
        "image/png" => "image/png",
        "image/webp" => "image/webp",
        "image/gif" => "image/gif",
        _ => return Err(unavailable()),
    };

    Ok((
        [
            ("content-type", mime),
            ("cache-control", "private, max-age=900"),
            ("x-content-type-options", "nosniff"),
        ],
        image.bytes,
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_product_json_ld_and_relative_image() {
        let html = r#"<script type="application/ld+json">
            {"@type":"Product","name":"Example","brand":{"name":"Brand"},
             "image":"/photo.png","offers":{"price":"25.90","priceCurrency":"EUR"}}
        </script>"#;
        let url = reqwest::Url::parse("https://example.org/product").unwrap();
        let product = parse_product(html, &url).unwrap();
        assert_eq!(product.title, "Example");
        assert_eq!(product.price_minor, Some(2590));
        assert_eq!(product.image_url, "https://example.org/photo.png");
    }
}
