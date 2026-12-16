use std::time::Duration;

use reqwest::{Client, Url};

use crate::public_network::public_ipv4;
pub(crate) use crate::public_network::public_url;

pub(crate) struct Download {
    pub url: Url,
    pub content_type: String,
    pub bytes: Vec<u8>,
}

/// Pin a checked DNS address to avoid DNS rebinding. Redirects are handled
/// manually, so every destination is revalidated. No cookies or tokens
/// from the original client are sent to the remote site.
pub(crate) async fn download(value: &str, max_bytes: usize) -> Result<Download, ()> {
    let mut url = public_url(value).ok_or(())?;

    tokio::time::timeout(Duration::from_secs(20), async {
        for _ in 0..4 {
            let host = url.domain().ok_or(())?.to_owned();
            let addresses = tokio::net::lookup_host((host.as_str(), 443))
                .await
                .map_err(|_| ())?;
            let address = addresses
                .filter(|address| match address.ip() {
                    std::net::IpAddr::V4(ip) => public_ipv4(ip),
                    _ => false,
                })
                .next()
                .ok_or(())?;

            let client = Client::builder()
                .no_proxy()
                .resolve(&host, address)
                .redirect(reqwest::redirect::Policy::none())
                .timeout(Duration::from_secs(8))
                .user_agent("Unwrap/0.7.3 (product link preview)")
                .build()
                .map_err(|_| ())?;

            let mut response = client.get(url.clone()).send().await.map_err(|_| ())?;

            if response.status().is_redirection() {
                let location = response
                    .headers()
                    .get(reqwest::header::LOCATION)
                    .and_then(|value| value.to_str().ok())
                    .ok_or(())?;
                let next = url.join(location).map_err(|_| ())?;
                url = public_url(next.as_str()).ok_or(())?;
                continue;
            }

            if !response.status().is_success()
                || response
                    .content_length()
                    .is_some_and(|size| size > max_bytes as u64)
            {
                return Err(());
            }

            let content_type = response
                .headers()
                .get(reqwest::header::CONTENT_TYPE)
                .and_then(|value| value.to_str().ok())
                .unwrap_or("")
                .split(';')
                .next()
                .unwrap_or("")
                .trim()
                .to_ascii_lowercase();

            let mut bytes = Vec::new();
            while let Some(chunk) = response.chunk().await.map_err(|_| ())? {
                if bytes.len().saturating_add(chunk.len()) > max_bytes {
                    return Err(());
                }
                bytes.extend_from_slice(&chunk);
            }

            return Ok(Download {
                url,
                content_type,
                bytes,
            });
        }

        Err(())
    })
    .await
    .map_err(|_| ())?
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::net::Ipv4Addr;

    #[test]
    fn rejects_internal_networks_and_credentials() {
        for url in [
            "http://example.org",
            "https://127.0.0.1",
            "https://[::1]",
            "https://router.local/",
            "https://example.org:8443",
            "https://user:pass@example.org",
        ] {
            assert!(public_url(url).is_none());
        }
        assert!(!public_ipv4(Ipv4Addr::new(192, 168, 1, 1)));
        assert!(!public_ipv4(Ipv4Addr::new(169, 254, 169, 254)));
        assert!(public_ipv4(Ipv4Addr::new(8, 8, 8, 8)));
    }
}
