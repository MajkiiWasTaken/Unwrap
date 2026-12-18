mod account;
mod auth;
mod catalog;
mod dashboard;
mod email_recovery;
mod events;
mod families;
mod favorites;
mod live_catalog;
mod mailer;
mod notifications;
mod product_preview;
mod profile;
mod public_network;
mod remote_http;
mod reservations;
mod web_session;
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

    web_session::validate_configuration()?;
    mailer::configure()?;

    // Wish creation and updates accept larger bodies for embedded photos.
    let app = Router::new()
        .route("/health", get(|| async { "OK" }))
        .route("/ready", get(readiness))
        .route("/account/delete", get(account::delete_page))
        .route("/account/delete.css", get(account::delete_style))
        .route("/account/delete.js", get(account::delete_script))
        .route("/api/v1/catalog", get(catalog::search))
        .route("/api/v1/catalog/live", get(live_catalog::search))
        .route("/api/v1/catalog/preview", get(product_preview::preview))
        .route("/api/v1/catalog/image", get(product_preview::image))
        .route("/api/v1/favorites", get(favorites::list))
        .route("/api/v1/favorites/products", put(favorites::save_product))
        .route(
            "/api/v1/favorites/products/{id}",
            delete(favorites::remove_product),
        )
        .route(
            "/api/v1/favorites/products/{id}/history",
            get(favorites::price_history),
        )
        .route("/api/v1/favorites/merchants", put(favorites::save_merchant))
        .route(
            "/api/v1/favorites/merchants/{id}",
            delete(favorites::remove_merchant),
        )
        .route(
            "/api/v1/favorites/merchant-offers",
            get(favorites::shop_offers),
        )
        .route("/api/v1/auth/register", post(auth::register))
        .route("/api/v1/auth/login", post(auth::login))
        .route("/api/v1/auth/logout", post(auth::logout))
        .route("/api/v1/auth/web-session", post(auth::restore_web))
        .route(
            "/api/v1/auth/email/request",
            post(email_recovery::request_verification),
        )
        .route(
            "/api/v1/auth/email/confirm",
            post(email_recovery::confirm_verification),
        )
        .route(
            "/api/v1/auth/password/request",
            post(email_recovery::request_reset),
        )
        .route(
            "/api/v1/auth/password/reset",
            post(email_recovery::reset_password),
        )
        .route("/api/v1/auth/delete-account", post(account::remove))
        .route("/api/v1/me", get(auth::me))
        .route("/api/v1/dashboard", get(dashboard::summary))
        .route("/api/v1/notifications", get(notifications::inbox))
        .route(
            "/api/v1/notifications/settings",
            put(notifications::settings),
        )
        .route(
            "/api/v1/notifications/read-all",
            put(notifications::mark_all_read),
        )
        .route(
            "/api/v1/notifications/{id}/read",
            put(notifications::mark_read),
        )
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
            post(families::invite)
                .put(families::ensure_invite)
                .delete(families::revoke_invite),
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
    axum::serve(listener, app)
        .with_graceful_shutdown(shutdown_signal())
        .await?;

    Ok(())
}

// Readiness checks database availability, not catalog crawling progress.
async fn readiness(
    axum::extract::State(pool): axum::extract::State<sqlx::PgPool>,
) -> axum::http::StatusCode {
    use axum::http::StatusCode;
    match tokio::time::timeout(
        std::time::Duration::from_secs(2),
        sqlx::query("SELECT 1").execute(&pool),
    )
    .await
    {
        Ok(Ok(_)) => StatusCode::OK,
        _ => StatusCode::SERVICE_UNAVAILABLE,
    }
}

async fn shutdown_signal() {
    #[cfg(unix)]
    {
        if let Ok(mut terminate) =
            tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())
        {
            tokio::select! {
                _ = tokio::signal::ctrl_c() => {},
                _ = terminate.recv() => {},
            }
            return;
        }
    }
    let _ = tokio::signal::ctrl_c().await;
}
