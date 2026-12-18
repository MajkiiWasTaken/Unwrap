//! Server-side email delivery. Codes and credentials are never logged.
use std::{env, sync::OnceLock, time::Duration};

use lettre::{
    AsyncSmtpTransport, AsyncTransport, Message, Tokio1Executor, message::Mailbox,
    transport::smtp::authentication::Credentials,
};

use crate::auth::{Error, error};
use axum::http::StatusCode;

pub struct Mailer {
    smtp: AsyncSmtpTransport<Tokio1Executor>,
    from: Mailbox,
    pub secret: Vec<u8>,
}

static MAILER: OnceLock<Mailer> = OnceLock::new();

pub fn configure() -> Result<(), Box<dyn std::error::Error>> {
    let mode = env::var("UNWRAP_MAIL_MODE").unwrap_or_default();
    if mode.is_empty() || mode == "disabled" {
        return Ok(());
    }

    let secret = hex::decode(env::var("UNWRAP_MAIL_SECRET")?)
        .map_err(|_| "UNWRAP_MAIL_SECRET must be hexadecimal")?;
    if secret.len() != 32 {
        return Err("UNWRAP_MAIL_SECRET must contain 32 random bytes".into());
    }

    let (builder, from) = if mode == "local" {
        // Never allow the captured development inbox on a public API.
        let bind = env::var("UNWRAP_BIND").unwrap_or_else(|_| "127.0.0.1:8080".into());
        if !bind
            .parse::<std::net::SocketAddr>()
            .is_ok_and(|address| address.ip().is_loopback())
        {
            return Err("Local email mode requires a loopback API bind".into());
        }
        // Unencrypted SMTP is supported only for explicit loopback development.
        (
            AsyncSmtpTransport::<Tokio1Executor>::builder_dangerous("127.0.0.1").port(1025),
            "Unwrap <unwrap@example.test>".parse::<Mailbox>()?,
        )
    } else if mode == "smtp" {
        let host = env::var("UNWRAP_SMTP_HOST")?;
        let port = env::var("UNWRAP_SMTP_PORT")
            .unwrap_or_else(|_| "587".into())
            .parse::<u16>()?;
        let username = env::var("UNWRAP_SMTP_USERNAME")?;
        let password = env::var("UNWRAP_SMTP_PASSWORD")?;
        let from = env::var("UNWRAP_SMTP_FROM")?.parse::<Mailbox>()?;

        // STARTTLS is required; credentials never go over plain SMTP.
        let builder = AsyncSmtpTransport::<Tokio1Executor>::starttls_relay(&host)?
            .port(port)
            .credentials(Credentials::new(username, password));
        (builder, from)
    } else {
        return Err("UNWRAP_MAIL_MODE must be disabled, local or smtp".into());
    };

    let smtp = builder.timeout(Some(Duration::from_secs(10))).build();
    MAILER
        .set(Mailer { smtp, from, secret })
        .map_err(|_| "Mailer already configured")?;
    println!("Unwrap email delivery configured");
    Ok(())
}

pub fn configured() -> Result<&'static Mailer, Error> {
    MAILER
        .get()
        .ok_or_else(|| error(StatusCode::SERVICE_UNAVAILABLE, "mail_unavailable"))
}

impl Mailer {
    pub async fn send_code(
        &self,
        address: &str,
        code: &str,
        purpose: &str,
        czech: bool,
    ) -> Result<(), ()> {
        let (subject, body) = match (purpose, czech) {
            ("verify", true) => (
                "Unwrap – ověření e-mailu",
                format!(
                    "Tvůj ověřovací kód je: {code}\n\nPlatí 15 minut. Pokud jsi o kód nežádal/a, zprávu ignoruj."
                ),
            ),
            ("verify", false) => (
                "Unwrap – verify your email",
                format!(
                    "Your verification code is: {code}\n\nIt expires in 15 minutes. If you did not request it, ignore this message."
                ),
            ),
            (_, true) => (
                "Unwrap – obnova hesla",
                format!(
                    "Tvůj kód pro obnovu hesla je: {code}\n\nPlatí 15 minut. Pokud jsi o kód nežádal/a, zprávu ignoruj."
                ),
            ),
            (_, false) => (
                "Unwrap – password reset",
                format!(
                    "Your password reset code is: {code}\n\nIt expires in 15 minutes. If you did not request it, ignore this message."
                ),
            ),
        };

        let recipient = address.parse::<lettre::Address>().map_err(|_| ())?;
        let message = Message::builder()
            .from(self.from.clone())
            .to(Mailbox::new(None, recipient))
            .subject(subject)
            .body(body)
            .map_err(|_| ())?;
        tokio::time::timeout(Duration::from_secs(15), self.smtp.send(message))
            .await
            .map_err(|_| ())?
            .map_err(|_| ())?;
        Ok(())
    }
}
