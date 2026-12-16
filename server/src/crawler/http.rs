use std::{io::Read, net::IpAddr, time::Duration};

use reqwest::{Client, StatusCode, Url};
use robotstxt::DefaultMatcher;

use crate::public_network::public_ipv4;

use super::config::Source;

const USER_AGENT: &str = "UnwrapCrawler";
const MAX_ROBOTS: usize = 512 * 1024;
pub const MAX_SITEMAP: usize = 50 * 1024 * 1024;
pub const MAX_PAGE: usize = 3 * 1024 * 1024;

pub enum Fetch {
    Data { bytes: Vec<u8>, noindex: bool },
    Gone,
    Skip(String),
    Stop(String),
}

pub struct Site {
    client: Client,
    delay: Duration,
    robots: String,
}

impl Site {
    pub async fn open(source: &Source) -> Result<Self, Box<dyn std::error::Error + Send + Sync>> {
        let origin = Url::parse(&source.origin)?;
        let host = origin.domain().ok_or("Missing hostname")?.to_owned();
        let addresses = tokio::time::timeout(
            Duration::from_secs(10),
            tokio::net::lookup_host((host.as_str(), 443)),
        )
        .await??;
        let address = addresses
            .filter(|address| matches!(address.ip(), IpAddr::V4(ip) if public_ipv4(ip)))
            .next()
            .ok_or("No public IPv4 address")?;

        // DNS pinning and disabled redirects keep requests on the approved origin.
        let client = Client::builder()
            .no_proxy()
            .resolve(&host, address)
            .redirect(reqwest::redirect::Policy::none())
            .timeout(Duration::from_secs(30))
            .user_agent("UnwrapCrawler/0.7.3")
            .build()?;
        let mut site = Self {
            client,
            delay: Duration::from_millis(source.delay_ms),
            robots: String::new(),
        };

        // Fail closed on network errors, access denial, and invalid robots files.
        let robots_url = origin.join("/robots.txt")?;
        match site.get(&robots_url, MAX_ROBOTS).await {
            Fetch::Data { bytes, .. } => {
                site.robots = String::from_utf8(bytes)?;
                if site.robots.trim_start().starts_with('<') {
                    return Err("Invalid robots.txt".into());
                }
            }
            Fetch::Gone => {}
            Fetch::Skip(reason) | Fetch::Stop(reason) => {
                return Err(format!("robots.txt: {reason}").into());
            }
        }

        // Include all advertised crawl delays conservatively.
        for line in site.robots.lines() {
            let line = line.split('#').next().unwrap_or("");
            if let Some((key, value)) = line.split_once(':') {
                if key.trim().eq_ignore_ascii_case("crawl-delay") {
                    let seconds: f64 = value.trim().parse().map_err(|_| "Invalid crawl-delay")?;
                    if !seconds.is_finite() || !(0.0..=3600.0).contains(&seconds) {
                        return Err("Unsupported crawl-delay".into());
                    }
                    site.delay = site.delay.max(Duration::from_secs_f64(seconds));
                }
            }
        }
        Ok(site)
    }

    pub fn allows(&self, url: &Url) -> bool {
        DefaultMatcher::default().one_agent_allowed_by_robots(
            &self.robots,
            USER_AGENT,
            url.as_str(),
        )
    }

    pub fn sitemap_urls(&self) -> Vec<String> {
        self.robots
            .lines()
            .filter_map(|line| {
                let (key, value) = line.split_once(':')?;
                key.trim()
                    .eq_ignore_ascii_case("sitemap")
                    .then(|| value.trim().to_owned())
            })
            .collect()
    }

    pub async fn get(&self, url: &Url, max_bytes: usize) -> Fetch {
        // Sequential requests and a delay also apply after a failed download.
        tokio::time::sleep(self.delay).await;
        let mut response = match self.client.get(url.clone()).send().await {
            Ok(response) => response,
            Err(error) => {
                let reason = if error.is_timeout() {
                    "network timeout"
                } else if error.is_connect() {
                    "connection failed"
                } else {
                    "request failed"
                };
                return Fetch::Stop(reason.into());
            }
        };
        let status = response.status();
        if matches!(status, StatusCode::NOT_FOUND | StatusCode::GONE) {
            return Fetch::Gone;
        }
        // Do not retry or bypass rate-limit, challenge or access-denial responses.
        if matches!(
            status,
            StatusCode::TOO_MANY_REQUESTS | StatusCode::FORBIDDEN | StatusCode::UNAUTHORIZED
        ) || status.is_server_error()
        {
            return Fetch::Stop(format!("HTTP {status}"));
        }
        if !status.is_success() {
            return Fetch::Skip(format!("HTTP {status}"));
        }
        if response
            .content_length()
            .is_some_and(|size| size > max_bytes as u64)
        {
            return Fetch::Skip("response exceeds size limit".into());
        }
        let noindex = response
            .headers()
            .get_all("x-robots-tag")
            .iter()
            .filter_map(|value| value.to_str().ok())
            .any(|value| is_noindex(value));

        let mut bytes = Vec::new();
        loop {
            match response.chunk().await {
                Ok(Some(chunk)) if bytes.len() + chunk.len() <= max_bytes => {
                    bytes.extend_from_slice(&chunk);
                }
                Ok(None) => break,
                Ok(Some(_)) => return Fetch::Skip("response exceeds size limit".into()),
                Err(_) => return Fetch::Stop("response body failed".into()),
            }
        }
        if bytes.starts_with(&[0x1f, 0x8b]) {
            let mut decoded = Vec::new();
            let decoder = flate2::read::GzDecoder::new(bytes.as_slice());
            if decoder
                .take(max_bytes as u64 + 1)
                .read_to_end(&mut decoded)
                .is_err()
                || decoded.len() > max_bytes
            {
                return Fetch::Skip("invalid or oversized gzip".into());
            }
            bytes = decoded;
        }
        Fetch::Data { bytes, noindex }
    }
}

pub fn is_noindex(value: &str) -> bool {
    value
        .split(|c: char| c == ',' || c == ':' || c.is_whitespace())
        .any(|word| word.eq_ignore_ascii_case("noindex") || word.eq_ignore_ascii_case("none"))
}
