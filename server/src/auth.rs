use crate::web_session;
use argon2::{Argon2, PasswordHash, PasswordHasher, PasswordVerifier, password_hash::SaltString};
use axum::{
    Json,
    extract::State,
    http::{HeaderMap, StatusCode, header},
    response::{IntoResponse, Response},
};
use rand_core::{OsRng, RngCore};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use sqlx::PgPool;
use tokio::sync::Semaphore;
use uuid::Uuid;

const PASSWORD_LIMIT: i16 = 10;
static PASSWORD_WORKERS: Semaphore = Semaphore::const_new(4);

fn throttled() -> Error {
    error(StatusCode::TOO_MANY_REQUESTS, "auth_rate_limit")
}

/// Charge attempts atomically before doing expensive password work.
/// Successful authentication clears the current window.
pub(crate) async fn charge_password_attempt(pool: &PgPool, user: Uuid) -> Result<(), Error> {
    let count: Option<i16> = sqlx::query_scalar(
        r#"
        INSERT INTO password_attempts(user_id, attempts) VALUES ($1, 1)
        ON CONFLICT (user_id) DO UPDATE SET
          window_started_at = CASE
            WHEN password_attempts.window_started_at <= now() - interval '10 minutes'
            THEN now() ELSE password_attempts.window_started_at END,
          attempts = CASE
            WHEN password_attempts.window_started_at <= now() - interval '10 minutes'
            THEN 1 ELSE password_attempts.attempts + 1 END
        WHERE password_attempts.attempts < $2
           OR password_attempts.window_started_at <= now() - interval '10 minutes'
        RETURNING attempts
        "#,
    )
    .bind(user)
    .bind(PASSWORD_LIMIT)
    .fetch_optional(pool)
    .await
    .map_err(|_| internal())?;
    count.map(|_| ()).ok_or_else(throttled)
}

pub(crate) async fn verify_password(
    pool: &PgPool,
    user: Uuid,
    hash: String,
    password: String,
) -> Result<(), Error> {
    // Limit both concurrent Argon2 work and repeated guesses on one account.
    let permit = PASSWORD_WORKERS.try_acquire().map_err(|_| throttled())?;
    charge_password_attempt(pool, user).await?;
    let valid = tokio::task::spawn_blocking(move || {
        let _permit = permit;
        PasswordHash::new(&hash).is_ok_and(|parsed| {
            Argon2::default()
                .verify_password(password.as_bytes(), &parsed)
                .is_ok()
        })
    })
    .await
    .map_err(|_| internal())?;
    if !valid {
        return Err(unauthorized());
    }
    sqlx::query("DELETE FROM password_attempts WHERE user_id=$1")
        .bind(user)
        .execute(pool)
        .await
        .map_err(|_| internal())?;
    Ok(())
}

pub(crate) type Error = (StatusCode, Json<Value>);
pub(crate) fn error(status: StatusCode, code: &str) -> Error {
    (status, Json(json!({"error": code})))
}
pub(crate) fn internal() -> Error {
    error(StatusCode::INTERNAL_SERVER_ERROR, "internal")
}
fn unauthorized() -> Error {
    error(StatusCode::UNAUTHORIZED, "invalid_credentials")
}

#[derive(Deserialize)]
pub struct Register {
    email: String,
    display_name: String,
    password: String,
}
#[derive(Deserialize)]
pub struct Login {
    email: String,
    password: String,
}
#[derive(Serialize, sqlx::FromRow)]
pub struct User {
    pub(crate) id: Uuid,
    pub(crate) email: String,
    pub(crate) display_name: String,
    pub(crate) bio: String,
    pub(crate) avatar_version: Option<Uuid>,
    pub(crate) birthday: Option<String>,
    pub(crate) email_verified: bool,
}
#[derive(Serialize)]
pub struct Session {
    token: String,
    user: User,
}

fn digest(token: &str) -> String {
    hex::encode(Sha256::digest(token.as_bytes()))
}
fn bearer(headers: &HeaderMap) -> Result<&str, Error> {
    web_session::request_token(headers).ok_or_else(unauthorized)
}
// Store only the hash of the bearer token; the raw token stays with the client.
async fn session(pool: &PgPool, user: User, expected_hash: &str) -> Result<Session, Error> {
    let mut random = [0u8; 32];
    OsRng.fill_bytes(&mut random);
    let token = hex::encode(random);

    // Serialize session creation with password resets. A login that checked
    // the old password cannot create a fresh session after a reset.
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    let current_hash: Option<String> =
        sqlx::query_scalar("SELECT password_hash FROM users WHERE id=$1 FOR UPDATE")
            .bind(user.id)
            .fetch_optional(&mut *tx)
            .await
            .map_err(|_| internal())?;

    if current_hash.as_deref() != Some(expected_hash) {
        return Err(unauthorized());
    }
    sqlx::query("INSERT INTO sessions(token_hash,user_id) VALUES ($1,$2)")
        .bind(digest(&token))
        .bind(user.id)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;
    tx.commit().await.map_err(|_| internal())?;
    Ok(Session { token, user })
}

fn login_response(status: StatusCode, session: Session, browser: bool) -> Result<Response, Error> {
    if browser {
        let raw = session.token;
        let public_session = Session {
            token: web_session::marker(&raw),
            user: session.user,
        };
        web_session::session_response(status, public_session, Some(&raw))
    } else {
        web_session::session_response(status, session, None)
    }
}

/// Reuse the same bounded Argon2 worker pool for registration and recovery.
pub(crate) async fn hash_password(password: String) -> Result<String, Error> {
    let permit = PASSWORD_WORKERS.try_acquire().map_err(|_| throttled())?;
    tokio::task::spawn_blocking(move || {
        let _permit = permit;
        Argon2::default()
            .hash_password(password.as_bytes(), &SaltString::generate(&mut OsRng))
            .map(|hash| hash.to_string())
    })
    .await
    .map_err(|_| internal())?
    .map_err(|_| internal())
}

pub(crate) fn valid_password(password: &str) -> bool {
    password.chars().count() >= 6 && password.len() <= 1024
}

// Password hashing is performed on a blocking worker, outside the async runtime.
pub async fn register(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<Register>,
) -> Result<Response, Error> {
    let browser = web_session::browser_requested(&headers)?;
    let email = input.email.trim().to_ascii_lowercase();
    let name = input.display_name.trim().to_owned();
    let valid_email = email.parse::<lettre::Address>().is_ok()
        && email
            .split_once('@')
            .is_some_and(|(_, domain)| domain.contains('.'));
    if !valid_email
        || email.len() > 254
        || email.chars().any(char::is_whitespace)
        || name.is_empty()
        || name.chars().count() > 80
        || !valid_password(&input.password)
    {
        return Err(error(StatusCode::BAD_REQUEST, "invalid_input"));
    }
    let hash = hash_password(input.password).await?;
    let user = sqlx::query_as::<_, User>(
        r#"
            INSERT INTO users (id, email, display_name, password_hash)
            VALUES ($1, $2, $3, $4)
            RETURNING id, email, display_name, bio, avatar_version, birthday,
                      (email_verified_at IS NOT NULL) AS email_verified
        "#,
    )
    .bind(Uuid::new_v4())
    .bind(email)
    .bind(name)
    .bind(&hash)
    .fetch_one(&pool)
    .await
    .map_err(|e| {
        if e.as_database_error()
            .is_some_and(|d| d.is_unique_violation())
        {
            error(StatusCode::CONFLICT, "email_exists")
        } else {
            internal()
        }
    })?;
    login_response(
        StatusCode::CREATED,
        session(&pool, user, &hash).await?,
        browser,
    )
}

pub async fn login(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<Login>,
) -> Result<Response, Error> {
    let browser = web_session::browser_requested(&headers)?;
    if input.password.len() > 1024 || input.email.len() > 254 {
        return Err(unauthorized());
    }
    let row = sqlx::query_as::<_, (Uuid, String, String, String, String, Option<Uuid>, Option<String>, bool)>(
        "SELECT id, email, display_name, password_hash, bio, avatar_version, birthday, (email_verified_at IS NOT NULL) FROM users WHERE email=$1"
    )
        .bind(input.email.trim().to_ascii_lowercase())
        .fetch_optional(&pool)
        .await
        .map_err(|_| internal())?;
    let (id, email, display_name, hash, bio, avatar_version, birthday, email_verified) =
        row.ok_or_else(unauthorized)?;
    verify_password(&pool, id, hash.clone(), input.password).await?;
    let session = session(
        &pool,
        User {
            id,
            email,
            display_name,
            bio,
            avatar_version,
            birthday,
            email_verified,
        },
        &hash,
    )
    .await?;
    login_response(StatusCode::OK, session, browser)
}

async fn session_user(pool: &PgPool, token: &str) -> Result<User, Error> {
    let user = sqlx::query_as::<_, User>(
        r#"
            WITH renewed AS (UPDATE sessions
                SET expires_at = now () + interval '30 days'
                WHERE token_hash = $1 AND expires_at > now ()
                RETURNING user_id)
            SELECT u.id, u.email, u.display_name, u.bio, u.avatar_version, u.birthday,
                   (u.email_verified_at IS NOT NULL) AS email_verified
            FROM users u
            JOIN renewed r
            ON r.user_id = u.id
        "#,
    )
    .bind(digest(token))
    .fetch_optional(pool)
    .await
    .map_err(|_| internal())?
    .ok_or_else(unauthorized)?;
    Ok(user)
}

pub async fn me(State(pool): State<PgPool>, headers: HeaderMap) -> Result<Json<User>, Error> {
    Ok(Json(session_user(&pool, bearer(&headers)?).await?))
}

/// Restore a browser session after reload without returning the raw cookie.
pub async fn restore_web(
    State(pool): State<PgPool>,
    headers: HeaderMap,
) -> Result<Response, Error> {
    if !web_session::browser_requested(&headers)? {
        return Err(unauthorized());
    }
    let token = web_session::cookie_token(&headers).ok_or_else(unauthorized)?;
    let user = session_user(&pool, token).await?;
    login_response(
        StatusCode::OK,
        Session {
            token: token.to_owned(),
            user,
        },
        true,
    )
}

pub async fn logout(State(pool): State<PgPool>, headers: HeaderMap) -> Result<Response, Error> {
    let token = bearer(&headers)?;
    let is_web = headers
        .get(header::AUTHORIZATION)
        .and_then(|value| value.to_str().ok())
        .is_some_and(|value| value.starts_with("Bearer web."));
    sqlx::query("DELETE FROM sessions WHERE token_hash=$1")
        .bind(digest(token))
        .execute(&pool)
        .await
        .map_err(|_| internal())?;
    let mut response = StatusCode::NO_CONTENT.into_response();
    if is_web {
        response
            .headers_mut()
            .insert(header::SET_COOKIE, web_session::clear_cookie());
    }
    Ok(response)
}

// Protected endpoints validate and renew the session before accessing user data.
pub(crate) async fn user_id(pool: &PgPool, headers: &HeaderMap) -> Result<Uuid, Error> {
    sqlx::query_scalar(
        r#"
            UPDATE sessions
            SET expires_at = now () + interval '30 days'
            WHERE token_hash = $1 AND expires_at > now ()
            RETURNING user_id
        "#,
    )
    .bind(digest(bearer(headers)?))
    .fetch_optional(pool)
    .await
    .map_err(|_| internal())?
    .ok_or_else(unauthorized)
}
