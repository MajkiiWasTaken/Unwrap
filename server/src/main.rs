mod auth;
mod families;
mod wishes;

use axum::{Router, routing::{get, post}};
use sqlx::postgres::PgPoolOptions;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let url = std::env::var("DATABASE_URL")?;
    let pool = PgPoolOptions::new().max_connections(10).connect(&url).await?;
    sqlx::migrate!("../database/migrations").run(&pool).await?;
    let app = Router::new()
        .route("/health", get(|| async { "OK" }))
        .route("/api/v1/auth/register", post(auth::register))
        .route("/api/v1/auth/login", post(auth::login))
        .route("/api/v1/auth/logout", post(auth::logout))
        .route("/api/v1/me", get(auth::me))
        .route("/api/v1/families", get(families::list).post(families::create))
        .route("/api/v1/families/join", post(families::join))
        .route("/api/v1/families/{id}/invites", post(families::invite))
        .route("/api/v1/families/{id}/leave", post(families::leave))
        .route("/api/v1/wishes", get(wishes::list).post(wishes::create).layer(axum::extract::DefaultBodyLimit::max(3 * 1024 * 1024)))
        .route("/api/v1/wishes/{id}", axum::routing::put(wishes::update).delete(wishes::remove).layer(axum::extract::DefaultBodyLimit::max(3 * 1024 * 1024)))
        .route("/api/v1/wishes/{id}/photo", get(wishes::photo))
        .route("/api/v1/wishes/{id}/decision", post(wishes::decide))
        .layer(axum::extract::DefaultBodyLimit::max(16 * 1024))
        .with_state(pool);
    let address = std::env::var("UNWRAP_BIND").unwrap_or_else(|_| "127.0.0.1:8080".into());
    let listener = tokio::net::TcpListener::bind(&address).await?;
    println!("Unwrap API listening on {address}");
    axum::serve(listener, app).await?;
    Ok(())
}
