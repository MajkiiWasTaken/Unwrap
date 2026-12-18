//! Single-use email challenges, bound to the account and purpose.
use axum::{
    Json,
    extract::State,
    http::{HeaderMap, StatusCode},
};
use hmac::{Hmac, Mac};
use rand_core::{OsRng, RngCore};
use serde::Deserialize;
use sha2::Sha256;
use sqlx::{PgPool, Postgres, Transaction};
use tokio::sync::Semaphore;
use uuid::Uuid;

use crate::{
    auth::{Error, error, hash_password, internal, user_id, valid_password},
    mailer::{self, Mailer},
};

type EmailMac = Hmac<Sha256>;
static SEND_WORKERS: Semaphore = Semaphore::const_new(4);

const VERIFY: &str = "verify";
const RESET: &str = "reset";

#[derive(Deserialize)]
pub struct VerificationRequest {
    language: Option<String>,
}

#[derive(Deserialize)]
pub struct ResetRequest {
    email: String,
    language: Option<String>,
}

#[derive(Deserialize)]
pub struct ConfirmCode {
    code: String,
}

#[derive(Deserialize)]
pub struct ResetPassword {
    email: String,
    code: String,
    password: String,
}

fn normalized_email(email: &str) -> String {
    email.trim().to_ascii_lowercase()
}

fn valid_email(email: &str) -> bool {
    email.len() <= 254
        && !email.chars().any(char::is_whitespace)
        && email.parse::<lettre::Address>().is_ok()
}

fn valid_code(code: &str) -> bool {
    code.len() == 8 && code.bytes().all(|byte| byte.is_ascii_digit())
}

fn random_code() -> String {
    // Rejection sampling produces an unbiased eight-digit decimal code.
    loop {
        let value = OsRng.next_u32();
        if value < 4_200_000_000 {
            return format!("{:08}", value % 100_000_000);
        }
    }
}

fn code_mac(secret: &[u8], user: Uuid, purpose: &str, code: &str) -> EmailMac {
    let mut mac = EmailMac::new_from_slice(secret).expect("HMAC accepts any key length");
    mac.update(b"unwrap-email-v1:");
    mac.update(user.as_bytes());
    mac.update(purpose.as_bytes());
    mac.update(b":");
    mac.update(code.as_bytes());
    mac
}

fn invalid_code() -> Error {
    error(StatusCode::BAD_REQUEST, "invalid_email_code")
}

/// Limit each purpose to three messages per hour and one per minute.
/// The global budget is charged in the same transaction.
async fn charge_send(
    tx: &mut Transaction<'_, Postgres>,
    user: Uuid,
    purpose: &str,
) -> Result<bool, Error> {
    let count: Option<i32> = sqlx::query_scalar(
        r#"
        INSERT INTO email_send_limits(user_id, purpose) VALUES ($1, $2)
        ON CONFLICT (user_id, purpose) DO UPDATE SET
            window_started_at = CASE
                WHEN email_send_limits.window_started_at <= now() - interval '1 hour'
                THEN now() ELSE email_send_limits.window_started_at END,
            sends = CASE
                WHEN email_send_limits.window_started_at <= now() - interval '1 hour'
                THEN 1 ELSE email_send_limits.sends + 1 END,
            last_sent_at = now()
        WHERE email_send_limits.last_sent_at <= now() - interval '1 minute'
          AND (email_send_limits.sends < 3
            OR email_send_limits.window_started_at <= now() - interval '1 hour')
        RETURNING sends
        "#,
    )
    .bind(user)
    .bind(purpose)
    .fetch_optional(&mut **tx)
    .await
    .map_err(|_| internal())?;

    if count.is_none() {
        return Ok(false);
    }

    let total: Option<i32> = sqlx::query_scalar(
        r#"
        INSERT INTO email_send_budget(id) VALUES (true)
        ON CONFLICT (id) DO UPDATE SET
            window_started_at = CASE
                WHEN email_send_budget.window_started_at <= now() - interval '1 hour'
                THEN now() ELSE email_send_budget.window_started_at END,
            sends = CASE
                WHEN email_send_budget.window_started_at <= now() - interval '1 hour'
                THEN 1 ELSE email_send_budget.sends + 1 END
        WHERE email_send_budget.sends < 120
           OR email_send_budget.window_started_at <= now() - interval '1 hour'
        RETURNING sends
        "#,
    )
    .fetch_optional(&mut **tx)
    .await
    .map_err(|_| internal())?;
    Ok(total.is_some())
}

async fn issue_code(
    pool: &PgPool,
    mail: &Mailer,
    user: Uuid,
    purpose: &str,
    czech: bool,
) -> Result<(), Error> {
    let mut tx = pool.begin().await.map_err(|_| internal())?;
    // Always lock the account before touching challenge rows.
    let account: Option<(String, bool)> = sqlx::query_as(
        "SELECT email, (email_verified_at IS NOT NULL) FROM users WHERE id=$1 FOR UPDATE",
    )
    .bind(user)
    .fetch_optional(&mut *tx)
    .await
    .map_err(|_| internal())?;

    let Some((address, verified)) = account else {
        return Ok(());
    };

    // Password recovery is only available after the address was verified.
    if (purpose == RESET && !verified) || (purpose == VERIFY && verified) {
        return Ok(());
    }
    if !valid_email(&address) || !charge_send(&mut tx, user, purpose).await? {
        return Ok(());
    }

    let code = random_code();
    let digest = code_mac(&mail.secret, user, purpose, &code)
        .finalize()
        .into_bytes()
        .to_vec();

    sqlx::query(
        r#"
        INSERT INTO email_codes(user_id, purpose, code_mac, expires_at)
        VALUES ($1, $2, $3, now() + interval '15 minutes')
        ON CONFLICT (user_id, purpose) DO UPDATE SET
            code_mac = EXCLUDED.code_mac,
            expires_at = EXCLUDED.expires_at,
            attempts = 0
        "#,
    )
    .bind(user)
    .bind(purpose)
    .bind(digest)
    .execute(&mut *tx)
    .await
    .map_err(|_| internal())?;
    tx.commit().await.map_err(|_| internal())?;

    // SMTP happens outside transactions and outside the public HTTP response.
    if mail
        .send_code(&address, &code, purpose, czech)
        .await
        .is_err()
    {
        // No address, code or provider error is written into logs.
        eprintln!("Unwrap: email delivery failed");
    }
    Ok(())
}

pub async fn request_verification(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<VerificationRequest>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let verified: bool = sqlx::query_scalar(
        "SELECT EXISTS(SELECT 1 FROM users WHERE id=$1 AND email_verified_at IS NOT NULL)",
    )
    .bind(user)
    .fetch_one(&pool)
    .await
    .map_err(|_| internal())?;
    if verified {
        return Ok(StatusCode::NO_CONTENT);
    }

    let mail = mailer::configured()?;
    let permit = SEND_WORKERS
        .try_acquire()
        .map_err(|_| error(StatusCode::TOO_MANY_REQUESTS, "auth_rate_limit"))?;
    let czech = input.language.as_deref() == Some("cs");

    tokio::spawn(async move {
        let _permit = permit;
        if issue_code(&pool, mail, user, VERIFY, czech).await.is_err() {
            eprintln!("Unwrap: verification request failed");
        }
    });

    Ok(StatusCode::ACCEPTED)
}

pub async fn request_reset(
    State(pool): State<PgPool>,
    Json(input): Json<ResetRequest>,
) -> Result<StatusCode, Error> {
    let mail = mailer::configured()?;
    let email = normalized_email(&input.email);
    let czech = input.language.as_deref() == Some("cs");

    // Identical public status and no account lookup or SMTP on the request
    // path. Unknown, unverified and throttled accounts are not exposed.
    if let Ok(permit) = SEND_WORKERS.try_acquire() {
        tokio::spawn(async move {
            let _permit = permit;
            if !valid_email(&email) {
                return;
            }
            let user: Result<Option<Uuid>, _> = sqlx::query_scalar(
                "SELECT id FROM users WHERE email=$1 AND email_verified_at IS NOT NULL",
            )
            .bind(email)
            .fetch_optional(&pool)
            .await;
            if let Ok(Some(user)) = user {
                if issue_code(&pool, mail, user, RESET, czech).await.is_err() {
                    eprintln!("Unwrap: recovery request failed");
                }
            }
        });
    }

    Ok(StatusCode::ACCEPTED)
}

/// Called while the account row is locked. Failed attempts are committed by
/// the caller, so they cannot be rolled back by an invalid-code response.
async fn check_code(
    tx: &mut Transaction<'_, Postgres>,
    mail: &Mailer,
    user: Uuid,
    purpose: &str,
    code: &str,
) -> Result<bool, Error> {
    let stored: Option<Vec<u8>> = sqlx::query_scalar(
        r#"
        SELECT code_mac FROM email_codes
        WHERE user_id=$1 AND purpose=$2 AND expires_at > now() AND attempts < 5
        FOR UPDATE
        "#,
    )
    .bind(user)
    .bind(purpose)
    .fetch_optional(&mut **tx)
    .await
    .map_err(|_| internal())?;

    let Some(stored) = stored else {
        return Ok(false);
    };
    let valid = valid_code(code)
        && code_mac(&mail.secret, user, purpose, code)
            .verify_slice(&stored)
            .is_ok();

    if !valid {
        sqlx::query("UPDATE email_codes SET attempts=attempts+1 WHERE user_id=$1 AND purpose=$2")
            .bind(user)
            .bind(purpose)
            .execute(&mut **tx)
            .await
            .map_err(|_| internal())?;
    }
    Ok(valid)
}

pub async fn confirm_verification(
    State(pool): State<PgPool>,
    headers: HeaderMap,
    Json(input): Json<ConfirmCode>,
) -> Result<StatusCode, Error> {
    let user = user_id(&pool, &headers).await?;
    let mail = mailer::configured()?;
    let mut tx = pool.begin().await.map_err(|_| internal())?;

    let exists: Option<Uuid> = sqlx::query_scalar(
        "SELECT id FROM users WHERE id=$1 AND email_verified_at IS NULL FOR UPDATE",
    )
    .bind(user)
    .fetch_optional(&mut *tx)
    .await
    .map_err(|_| internal())?;

    if exists.is_none() || !check_code(&mut tx, mail, user, VERIFY, input.code.trim()).await? {
        tx.commit().await.map_err(|_| internal())?;
        return Err(invalid_code());
    }

    sqlx::query("UPDATE users SET email_verified_at=now() WHERE id=$1")
        .bind(user)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;
    sqlx::query("DELETE FROM email_codes WHERE user_id=$1 AND purpose='verify'")
        .bind(user)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;
    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn reset_password(
    State(pool): State<PgPool>,
    Json(input): Json<ResetPassword>,
) -> Result<StatusCode, Error> {
    let mail = mailer::configured()?;
    let email = normalized_email(&input.email);
    if !valid_password(&input.password) {
        return Err(error(StatusCode::BAD_REQUEST, "invalid_input"));
    }
    if !valid_email(&email) {
        return Err(invalid_code());
    }

    let mut tx = pool.begin().await.map_err(|_| internal())?;
    let user: Option<Uuid> = sqlx::query_scalar(
        "SELECT id FROM users WHERE email=$1 AND email_verified_at IS NOT NULL FOR UPDATE",
    )
    .bind(email)
    .fetch_optional(&mut *tx)
    .await
    .map_err(|_| internal())?;
    let Some(user) = user else {
        return Err(invalid_code());
    };

    if !check_code(&mut tx, mail, user, RESET, input.code.trim()).await? {
        tx.commit().await.map_err(|_| internal())?;
        return Err(invalid_code());
    }

    // Hash only after checking the code. A busy worker leaves the code intact.
    let hash = hash_password(input.password).await?;
    sqlx::query("UPDATE users SET password_hash=$2 WHERE id=$1")
        .bind(user)
        .bind(hash)
        .execute(&mut *tx)
        .await
        .map_err(|_| internal())?;

    // Change the password, consume the code and revoke all sessions atomically.
    for query in [
        "DELETE FROM email_codes WHERE user_id=$1",
        "DELETE FROM sessions WHERE user_id=$1",
        "DELETE FROM password_attempts WHERE user_id=$1",
    ] {
        sqlx::query(query)
            .bind(user)
            .execute(&mut *tx)
            .await
            .map_err(|_| internal())?;
    }
    tx.commit().await.map_err(|_| internal())?;
    Ok(StatusCode::NO_CONTENT)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn codes_are_eight_decimal_digits() {
        for _ in 0..100 {
            assert!(valid_code(&random_code()));
        }
        assert!(!valid_code("abc12345"));
        assert!(!valid_code("1234567"));
    }

    #[test]
    fn code_mac_is_bound_to_account_and_purpose() {
        let secret = [42; 32];
        let user = Uuid::new_v4();
        let digest = code_mac(&secret, user, VERIFY, "01234567")
            .finalize()
            .into_bytes();
        assert!(
            code_mac(&secret, user, VERIFY, "01234567")
                .verify_slice(&digest)
                .is_ok()
        );
        assert!(
            code_mac(&secret, user, RESET, "01234567")
                .verify_slice(&digest)
                .is_err()
        );
        assert!(
            code_mac(&secret, Uuid::new_v4(), VERIFY, "01234567")
                .verify_slice(&digest)
                .is_err()
        );
        assert!(
            code_mac(&secret, user, VERIFY, "01234568")
                .verify_slice(&digest)
                .is_err()
        );
    }
}
