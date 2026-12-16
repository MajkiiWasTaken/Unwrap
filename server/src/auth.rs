use argon2::{Argon2, PasswordHash, PasswordHasher, PasswordVerifier, password_hash::SaltString};
use axum::{
    Json,
    extract::State,
    http::{HeaderMap, StatusCode},
};
use rand_core::{OsRng, RngCore};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use sqlx::PgPool;
use uuid::Uuid;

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
    headers
        .get("authorization")
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Bearer "))
        .filter(|v| v.len() == 64 && v.bytes().all(|b| b.is_ascii_hexdigit()))
        .ok_or_else(unauthorized)
}
// Store only the hash of the bearer token; the raw token stays with the client.
async fn session(pool: &PgPool, user: User) -> Result<Json<Session>, Error> {
    let mut random = [0u8; 32];
    OsRng.fill_bytes(&mut random);
    let token = hex::encode(random);
    sqlx::query("INSERT INTO sessions(token_hash,user_id) VALUES ($1,$2)")
        .bind(digest(&token))
        .bind(user.id)
        .execute(pool)
        .await
        .map_err(|_| internal())?;
    Ok(Json(Session { token, user }))
}

// Password hashing is performed on a blocking worker, outside the async runtime.
pub async fn register(
    State(pool): State<PgPool>,
    Json(input): Json<Register>,
) -> Result<(StatusCode, Json<Session>), Error> {
    let email = input.email.trim().to_ascii_lowercase();
    let name = input.display_name.trim().to_owned();
    let valid_email = email
        .split_once('@')
        .is_some_and(|(a, b)| !a.is_empty() && b.contains('.') && !b.contains('@'));
    if !valid_email
        || email.len() > 254
        || email.chars().any(char::is_whitespace)
        || name.is_empty()
        || name.chars().count() > 80
        || input.password.chars().count() < 6
        || input.password.len() > 1024
    {
        return Err(error(StatusCode::BAD_REQUEST, "invalid_input"));
    }
    let hash = tokio::task::spawn_blocking(move || {
        Argon2::default()
            .hash_password(input.password.as_bytes(), &SaltString::generate(&mut OsRng))
            .map(|h| h.to_string())
    })
    .await
    .map_err(|_| internal())?
    .map_err(|_| internal())?;
    let user = sqlx::query_as::<_, User>(
        r#"
            INSERT INTO users (id, email, display_name, password_hash)
            VALUES ($1, $2, $3, $4)
            RETURNING id, email, display_name, bio, avatar_version, birthday
        "#,
    )
    .bind(Uuid::new_v4())
    .bind(email)
    .bind(name)
    .bind(hash)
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
    Ok((StatusCode::CREATED, session(&pool, user).await?))
}

pub async fn login(
    State(pool): State<PgPool>,
    Json(input): Json<Login>,
) -> Result<Json<Session>, Error> {
    if input.password.len() > 1024 || input.email.len() > 254 {
        return Err(unauthorized());
    }
    let row = sqlx::query_as::<_, (Uuid, String, String, String, String, Option<Uuid>, Option<String>)>(
        "SELECT id, email, display_name, password_hash, bio, avatar_version, birthday FROM users WHERE email=$1"
    )
        .bind(input.email.trim().to_ascii_lowercase())
        .fetch_optional(&pool)
        .await
        .map_err(|_| internal())?;
    let (id, email, display_name, hash, bio, avatar_version, birthday) =
        row.ok_or_else(unauthorized)?;
    let valid = tokio::task::spawn_blocking(move || {
        PasswordHash::new(&hash).is_ok_and(|parsed| {
            Argon2::default()
                .verify_password(input.password.as_bytes(), &parsed)
                .is_ok()
        })
    })
    .await
    .map_err(|_| internal())?;
    if !valid {
        return Err(unauthorized());
    }
    session(
        &pool,
        User {
            id,
            email,
            display_name,
            bio,
            avatar_version,
            birthday,
        },
    )
    .await
}

pub async fn me(State(pool): State<PgPool>, headers: HeaderMap) -> Result<Json<User>, Error> {
    let user = sqlx::query_as::<_, User>(
        r#"
            WITH renewed AS (UPDATE sessions
                SET expires_at = now () + interval '30 days'
                WHERE token_hash = $1 AND expires_at > now ()
                RETURNING user_id)
            SELECT u.id, u.email, u.display_name, u.bio, u.avatar_version, u.birthday
            FROM users u
            JOIN renewed r
            ON r.user_id = u.id
        "#,
    )
    .bind(digest(bearer(&headers)?))
    .fetch_optional(&pool)
    .await
    .map_err(|_| internal())?
    .ok_or_else(unauthorized)?;
    Ok(Json(user))
}

pub async fn logout(State(pool): State<PgPool>, headers: HeaderMap) -> Result<StatusCode, Error> {
    sqlx::query("DELETE FROM sessions WHERE token_hash=$1")
        .bind(digest(bearer(&headers)?))
        .execute(&pool)
        .await
        .map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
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
