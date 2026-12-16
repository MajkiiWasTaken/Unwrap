use axum::{
    Json,
    extract::{Query, State},
    http::StatusCode,
};
use serde::{Deserialize, Serialize};
use sqlx::PgPool;

use crate::auth::{Error, error, internal};

const PAGE_SIZE: i64 = 20;
const MAX_PAGE: u32 = 500;

#[derive(Default, Deserialize)]
#[serde(default)]
pub struct Search {
    q: String,
    category: String,
    brand: String,
    page: u32,
}

#[derive(Serialize, sqlx::FromRow)]
struct Category {
    slug: String,
    name_cs: String,
    name_en: String,
}

#[derive(Serialize, sqlx::FromRow)]
struct Product {
    id: String,
    title_cs: String,
    title_en: String,
    brand: String,
    category: String,
    product_url: String,
    price_minor: Option<i64>,
    currency: String,
    is_demo: bool,
}

#[derive(Serialize)]
pub struct CatalogPage {
    products: Vec<Product>,
    categories: Vec<Category>,
    brands: Vec<String>,
    has_more: bool,
}

/// Catalog data is public. This endpoint never reads accounts or wishlists.
pub async fn search(
    State(pool): State<PgPool>,
    Query(input): Query<Search>,
) -> Result<Json<CatalogPage>, Error> {
    if input.q.chars().count() > 120
        || input.category.chars().count() > 80
        || input.brand.chars().count() > 120
        || input.page > MAX_PAGE
    {
        return Err(error(StatusCode::BAD_REQUEST, "invalid_search"));
    }

    // Treat search words literally, including SQL wildcard characters.
    // Searching both translations lets users type either language.
    let terms: Vec<String> = input.q.split_whitespace().map(str::to_lowercase).collect();

    let mut products = sqlx::query_as::<_, Product>(
        r#"
        SELECT
            p.id, p.title_cs, p.title_en, p.brand, p.category,
            p.product_url, p.price_minor, p.currency, p.is_demo
        FROM catalog_products p
        JOIN catalog_categories c ON c.slug = p.category
        WHERE p.active
            AND ($2 = '' OR p.category = $2)
            AND ($3 = '' OR p.brand = $3)
            AND NOT EXISTS (
                SELECT 1
                FROM unnest($1::text[]) AS search_word(term)
                WHERE strpos(
                    catalog_search_text(concat_ws(' ',
                        p.title_cs, p.title_en, p.brand,
                        c.name_cs, c.name_en, c.slug
                    )),
                    catalog_search_text(search_word.term)
                ) = 0
            )
        ORDER BY p.brand, p.title_en, p.id
        LIMIT $4 OFFSET $5
        "#,
    )
    .bind(&terms[..])
    .bind(input.category.trim())
    .bind(input.brand.trim())
    .bind(PAGE_SIZE + 1)
    .bind(i64::from(input.page) * PAGE_SIZE)
    .fetch_all(&pool)
    .await
    .map_err(|_| internal())?;

    let has_more = products.len() > PAGE_SIZE as usize && input.page < MAX_PAGE;
    products.truncate(PAGE_SIZE as usize);

    // Keep filters stable even when the selected combination has no results.
    let categories = sqlx::query_as::<_, Category>(
        "SELECT slug, name_cs, name_en FROM catalog_categories ORDER BY slug",
    )
    .fetch_all(&pool)
    .await
    .map_err(|_| internal())?;

    let brands = sqlx::query_scalar(
        "SELECT DISTINCT brand FROM catalog_products WHERE active ORDER BY brand",
    )
    .fetch_all(&pool)
    .await
    .map_err(|_| internal())?;

    Ok(Json(CatalogPage {
        products,
        categories,
        brands,
        has_more,
    }))
}
