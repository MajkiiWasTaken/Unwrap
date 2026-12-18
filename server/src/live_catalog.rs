use std::time::Duration;

use axum::{
    Json,
    extract::{Query, State},
    http::{HeaderMap, StatusCode},
};
use serde::{Deserialize, Serialize};
use sqlx::PgPool;

use crate::auth::{Error, error, user_id};
use crate::remote_http::public_url;

// Small pages keep the mobile payload and image loading bounded.
const PAGE_SIZE: usize = 8;
const MAX_SEARCH_HITS: usize = 10_000;
const MAX_PAGE: u32 = ((MAX_SEARCH_HITS - 1) / PAGE_SIZE) as u32;

#[derive(Deserialize)]
pub struct Search {
    q: String,
    #[serde(default = "default_country")]
    country: String,
    #[serde(default)]
    page: u32,
}

fn default_country() -> String {
    "cz".into()
}

#[derive(Serialize, Deserialize, sqlx::FromRow)]
pub struct Offer {
    pub id: String,
    pub title: String,
    pub merchant: String,
    pub brand: Option<String>,
    #[serde(default)]
    pub price: Option<String>,
    pub price_minor: Option<i64>,
    pub currency: Option<String>,
    pub image_url: String,
    pub product_url: String,
    pub delivery: Option<String>,
}

#[derive(Serialize)]
pub struct SearchResults {
    products: Vec<Offer>,
    has_more: bool,
}

#[derive(Deserialize)]
struct MeiliResults {
    hits: Vec<Offer>,
}

/// URL syntax is checked here. Actual outbound requests additionally pin a
/// public DNS address and validate every redirect in remote_http.
pub(crate) fn trusted_image(value: &str) -> bool {
    public_url(value).is_some()
}

pub async fn search(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Query(input): Query<Search>,
) -> Result<Json<SearchResults>, Error> {
    user_id(&pool, &headers).await?;

    if input.q.chars().count() > 160
        || input.page > MAX_PAGE
        || !matches!(input.country.as_str(), "cz" | "sk" | "de" | "gb" | "us")
    {
        return Err(error(StatusCode::BAD_REQUEST, "invalid_search"));
    }

    let address =
        std::env::var("UNWRAP_MEILI_URL").unwrap_or_else(|_| "http://127.0.0.1:7700".into());
    let key = std::env::var("UNWRAP_MEILI_KEY")
        .ok()
        .filter(|value| !value.is_empty())
        .ok_or_else(|| error(StatusCode::SERVICE_UNAVAILABLE, "catalog_not_configured"))?;

    let client = reqwest::Client::builder()
        .timeout(Duration::from_secs(8))
        .redirect(reqwest::redirect::Policy::none())
        .build()
        .map_err(|_| error(StatusCode::BAD_GATEWAY, "catalog_provider_error"))?;

    let response = client
        .post(format!(
            "{}/indexes/offers/search",
            address.trim_end_matches('/')
        ))
        .bearer_auth(key)
        .json(&serde_json::json!({
            "q": input.q.trim(),
            "filter": format!("country = {}", input.country),
            "offset": input.page as usize * PAGE_SIZE,
            "limit": PAGE_SIZE + 1
        }))
        .send()
        .await
        .map_err(|_| error(StatusCode::BAD_GATEWAY, "catalog_provider_error"))?;

    // No index yet means the administrator hasn't imported any feeds.
    if response.status() == reqwest::StatusCode::NOT_FOUND {
        return Err(error(
            StatusCode::SERVICE_UNAVAILABLE,
            "catalog_empty_index",
        ));
    }
    if !response.status().is_success() {
        return Err(error(StatusCode::BAD_GATEWAY, "catalog_provider_error"));
    }

    let mut products = response
        .json::<MeiliResults>()
        .await
        .map_err(|_| error(StatusCode::BAD_GATEWAY, "catalog_provider_error"))?
        .hits;

    let has_more = products.len() > PAGE_SIZE && input.page < MAX_PAGE;
    products.truncate(PAGE_SIZE);

    Ok(Json(SearchResults { products, has_more }))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn mobile_catalog_pages_fit_search_index_limit() {
        assert_eq!(PAGE_SIZE, 8);
        assert_eq!(MAX_PAGE as usize * PAGE_SIZE + PAGE_SIZE, MAX_SEARCH_HITS);
    }
}
