mod auth;
mod families;
mod wishes;

use axum::{
    Router,
    extract::DefaultBodyLimit,
    routing::{get, post, put},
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
        .route("/api/v1/auth/register", post(auth::register))
        .route("/api/v1/auth/login", post(auth::login))
        .route("/api/v1/auth/logout", post(auth::logout))
        .route("/api/v1/me", get(auth::me))
        .route(
            "/api/v1/families",
            get(families::list).post(families::create),
        )
        .route("/api/v1/families/join", post(families::join))
        .route("/api/v1/families/{id}/invites", post(families::invite))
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
        .layer(DefaultBodyLimit::max(DEFAULT_BODY_LIMIT))
        .with_state(pool);

    let address = std::env::var("UNWRAP_BIND").unwrap_or_else(|_| "127.0.0.1:8080".into());

    let listener = tokio::net::TcpListener::bind(&address).await?;

    println!("Unwrap API listening on {address}");
    axum::serve(listener, app).await?;

    Ok(())
}
