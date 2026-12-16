mod auth;
mod catalog;
mod dashboard;
mod events;
mod families;
mod live_catalog;
mod product_preview;
mod profile;
mod public_network;
mod remote_http;
mod reservations;
mod wishes;

use axum::{
    Router,
    extract::DefaultBodyLimit,
    routing::{delete, get, post, put},
};
use sqlx::postgres::PgPoolOptions;

const DEFAULT_BODY_LIMIT: usize = 16 * 1024;
const WISH_BODY_LIMIT: usize = 3 * 1024 * 1024;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let url = std::env::var("DATABASE_URL")?;
    let pool = PgPoolOptions::new()
        .max_connections(10)
        .connect(&url)
        .await?;

    sqlx::migrate!("../database/migrations").run(&pool).await?;

    // Wish creation and updates accept larger bodies for embedded photos.
    let app = Router::new()
        .route("/health", get(|| async { "OK" }))
        .route("/api/v1/catalog", get(catalog::search))
        .route("/api/v1/catalog/live", get(live_catalog::search))
        .route("/api/v1/catalog/preview", get(product_preview::preview))
        .route("/api/v1/catalog/image", get(product_preview::image))
        .route("/api/v1/auth/register", post(auth::register))
        .route("/api/v1/auth/login", post(auth::login))
        .route("/api/v1/auth/logout", post(auth::logout))
        .route("/api/v1/me", get(auth::me))
        .route("/api/v1/dashboard", get(dashboard::summary))
        .route("/api/v1/profile", put(profile::update))
        .route(
            "/api/v1/profile/avatar",
            put(profile::upload_avatar)
                .delete(profile::remove_avatar)
                .layer(DefaultBodyLimit::max(profile::MAX_AVATAR_BYTES)),
        )
        .route("/api/v1/profile/{id}/avatar", get(profile::avatar))
        .route(
            "/api/v1/families",
            get(families::list).post(families::create),
        )
        .route("/api/v1/families/join", post(families::join))
        .route("/api/v1/families/{id}", put(families::rename))
        .route("/api/v1/families/{id}/events", post(events::create))
        .route(
            "/api/v1/families/{id}/events/{event}",
            put(events::update).delete(events::remove),
        )
        .route(
            "/api/v1/families/{id}/invites",
            post(families::invite).delete(families::revoke_invite),
        )
        .route(
            "/api/v1/families/{id}/members/{member}",
            delete(families::remove_member),
        )
        .route("/api/v1/families/{id}/leave", post(families::leave))
        .route(
            "/api/v1/wishes",
            get(wishes::list)
                .post(wishes::create)
                .layer(DefaultBodyLimit::max(WISH_BODY_LIMIT)),
        )
        .route(
            "/api/v1/wishes/{id}",
            put(wishes::update)
                .delete(wishes::remove)
                .layer(DefaultBodyLimit::max(WISH_BODY_LIMIT)),
        )
        .route("/api/v1/wishes/{id}/photo", get(wishes::photo))
        .route("/api/v1/wishes/{id}/decision", post(wishes::decide))
        .route(
            "/api/v1/wishes/{id}/reservation",
            post(reservations::reserve)
                .put(reservations::mark_purchased)
                .delete(reservations::cancel),
        )
        .layer(DefaultBodyLimit::max(DEFAULT_BODY_LIMIT))
        .with_state(pool);

    let address = std::env::var("UNWRAP_BIND").unwrap_or_else(|_| "127.0.0.1:8080".into());

    let listener = tokio::net::TcpListener::bind(&address).await?;

    println!("Unwrap API listening on {address}");
    axum::serve(listener, app).await?;

    Ok(())
}
