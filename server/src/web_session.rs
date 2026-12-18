//! Browser authentication without exposing the bearer credential to JavaScript.
use axum::{
    Json,
    http::{HeaderMap, HeaderValue, StatusCode, header},
    response::{IntoResponse, Response},
};
use serde::Serialize;
use sha2::{Digest, Sha256};

use crate::auth::{Error, error, internal};

const COOKIE_NAME: &str = "__Host-unwrap_session";
const MAX_AGE: u32 = 30 * 24 * 60 * 60;

pub fn valid_token(token: &str) -> bool {
    token.len() == 64 && token.bytes().all(|byte| byte.is_ascii_hexdigit())
}

pub fn validate_configuration() -> Result<(), &'static str> {
    let Ok(origin) = std::env::var("UNWRAP_WEB_ORIGIN") else {
        return Ok(());
    };
    let url = reqwest::Url::parse(&origin).map_err(|_| "Invalid UNWRAP_WEB_ORIGIN")?;
    if url.scheme() != "https"
        || url.domain().is_none_or(|host| !host.contains('.'))
        || !url.username().is_empty()
        || url.password().is_some()
        || url.port_or_known_default() != Some(443)
        || url.query().is_some()
        || url.fragment().is_some()
        || url.origin().ascii_serialization() != origin
    {
        return Err("UNWRAP_WEB_ORIGIN must be an HTTPS domain without a path");
    }
    Ok(())
}

/// Browser login/registration/restore explicitly opt in and require the
/// configured Origin. Native clients do not need an Origin header.
pub fn browser_requested(headers: &HeaderMap) -> Result<bool, Error> {
    if !headers.contains_key("x-unwrap-web") {
        return Ok(false);
    }
    let origin = std::env::var("UNWRAP_WEB_ORIGIN").ok();
    let request_origin = headers.get(header::ORIGIN).and_then(|v| v.to_str().ok());

    if headers.get("x-unwrap-web").and_then(|v| v.to_str().ok()) == Some("1")
        && origin.is_some()
        && request_origin == origin.as_deref()
    {
        return Ok(true);
    }
    Err(error(StatusCode::FORBIDDEN, "web_origin"))
}

pub fn cookie_token(headers: &HeaderMap) -> Option<&str> {
    let mut found = None;
    for header in headers.get_all(header::COOKIE).iter() {
        for item in header.to_str().ok()?.split(';') {
            let Some((name, value)) = item.trim().split_once('=') else {
                continue;
            };
            if name == COOKIE_NAME {
                if found.is_some() || !valid_token(value) {
                    return None;
                }
                found = Some(value);
            }
        }
    }
    found
}

/// A domain-separated digest is a request marker, not a bearer credential.
/// Requiring both the cookie and its marker prevents cross-site requests
/// and stops stale tabs from acting on a different logged-in account.
pub fn marker(token: &str) -> String {
    let mut hash = Sha256::new();
    hash.update(b"unwrap-web-request-v1:");
    hash.update(token.as_bytes());
    format!("web.{}", hex::encode(hash.finalize()))
}

pub fn request_token(headers: &HeaderMap) -> Option<&str> {
    let value = headers.get(header::AUTHORIZATION)?.to_str().ok()?;
    let value = value.strip_prefix("Bearer ")?;
    if valid_token(value) {
        return Some(value);
    }
    if std::env::var("UNWRAP_WEB_ORIGIN").is_err() {
        return None;
    }
    let cookie = cookie_token(headers)?;
    (value == marker(cookie)).then_some(cookie)
}

pub fn cookie(token: &str) -> Result<HeaderValue, Error> {
    HeaderValue::from_str(&format!(
        "{COOKIE_NAME}={token}; Path=/; Max-Age={MAX_AGE}; Secure; HttpOnly; SameSite=Strict"
    ))
    .map_err(|_| internal())
}

pub fn clear_cookie() -> HeaderValue {
    HeaderValue::from_static(
        "__Host-unwrap_session=; Path=/; Max-Age=0; Secure; HttpOnly; SameSite=Strict",
    )
}

pub fn session_response<T: Serialize>(
    status: StatusCode,
    body: T,
    browser_token: Option<&str>,
) -> Result<Response, Error> {
    let mut response = (status, Json(body)).into_response();
    response
        .headers_mut()
        .insert(header::CACHE_CONTROL, HeaderValue::from_static("no-store"));
    if let Some(token) = browser_token {
        response
            .headers_mut()
            .insert(header::SET_COOKIE, cookie(token)?);
    }
    Ok(response)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn marker_is_not_a_bearer_token() {
        let token = "a".repeat(64);
        assert!(valid_token(&token));
        assert!(!valid_token(&marker(&token)));
        assert_ne!(marker(&token), marker(&"b".repeat(64)));
    }

    #[test]
    fn cookie_rejects_duplicate_values() {
        let token = "a".repeat(64);
        let mut headers = HeaderMap::new();
        headers.insert(
            header::COOKIE,
            HeaderValue::from_str(&format!("other=1; {COOKIE_NAME}={token}")).unwrap(),
        );
        assert_eq!(cookie_token(&headers), Some(token.as_str()));
        headers.append(
            header::COOKIE,
            HeaderValue::from_str(&format!("{COOKIE_NAME}={token}")).unwrap(),
        );
        assert_eq!(cookie_token(&headers), None);
    }

    #[test]
    fn cookie_has_security_attributes() {
        let value = cookie(&"a".repeat(64)).unwrap();
        let value = value.to_str().unwrap();
        for attribute in ["Secure", "HttpOnly", "SameSite=Strict", "Path=/"] {
            assert!(value.contains(attribute));
        }
        assert!(!value.contains("Domain="));
    }
}
