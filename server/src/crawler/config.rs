use std::path::Path;

use reqwest::Url;
use serde::Deserialize;

use crate::public_network::public_url;

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Source {
    pub id: String,
    pub merchant: String,
    pub origin: String,
    pub country: String,
    pub currency: String,
    #[serde(default)]
    pub enabled: bool,
    #[serde(default)]
    pub sitemaps: Vec<String>,
    #[serde(default = "default_delay")]
    pub delay_ms: u64,
    #[serde(default = "default_budget")]
    pub max_requests: usize,
    #[serde(default = "default_refresh")]
    pub refresh_hours: i32,
}

fn default_delay() -> u64 {
    2000
}
fn default_budget() -> usize {
    200
}
fn default_refresh() -> i32 {
    168
}

impl Source {
    pub fn validate(&self) -> Result<(), String> {
        if self.id.is_empty()
            || self.id.len() > 65
            || !self
                .id
                .bytes()
                .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == b'-')
        {
            return Err("Invalid source ID".into());
        }
        let url = public_url(&self.origin).ok_or("Invalid HTTPS origin")?;
        if url.path() != "/" || url.query().is_some() || url.fragment().is_some() {
            return Err("Source origin must be a hostname, not a page".into());
        }
        let expected = match self.country.as_str() {
            "cz" => "CZK",
            "sk" | "de" => "EUR",
            "gb" => "GBP",
            "us" => "USD",
            _ => return Err("Unknown country".into()),
        };
        if self.currency != expected || self.merchant.trim().is_empty() {
            return Err("Invalid merchant or currency".into());
        }
        if !(1000..=60000).contains(&self.delay_ms)
            || !(1..=5000).contains(&self.max_requests)
            || !(1..=8760).contains(&self.refresh_hours)
        {
            return Err("Invalid crawl limits".into());
        }
        for sitemap in &self.sitemaps {
            if self.allowed_url(sitemap).is_none() {
                return Err("Sitemap must use the configured origin".into());
            }
        }
        Ok(())
    }

    pub fn source_id(&self) -> String {
        format!("crawl-{}", self.id)
    }

    // Only the configured HTTPS host may enter the crawl queue.
    pub fn allowed_url(&self, value: &str) -> Option<Url> {
        let origin = public_url(&self.origin)?;
        let mut url = public_url(value)?;
        if origin.origin() != url.origin() {
            return None;
        }
        url.set_fragment(None);
        Some(url)
    }
}

pub fn load(path: &Path) -> Result<Vec<Source>, Box<dyn std::error::Error + Send + Sync>> {
    let sources: Vec<Source> = serde_json::from_slice(&std::fs::read(path)?)?;
    let mut ids = std::collections::HashSet::new();
    for source in &sources {
        source.validate()?;
        if !ids.insert(&source.id) {
            return Err("Duplicate source ID".into());
        }
    }
    Ok(sources)
}
