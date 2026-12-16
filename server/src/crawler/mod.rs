mod config;
mod http;
mod product;
mod sitemap;
mod sitemap_policy;
mod storage;
mod url_policy;

use std::{
    collections::{HashSet, VecDeque},
    path::PathBuf,
    time::Duration,
};

use tokio::{task::JoinSet, time::Instant};

use reqwest::Url;
use sqlx::{PgPool, postgres::PgPoolOptions};

use config::Source;
use http::{Fetch, MAX_PAGE, MAX_SITEMAP, Site};

type Result<T> = std::result::Result<T, Box<dyn std::error::Error + Send + Sync>>;

pub async fn run() -> Result<()> {
    let mut args = std::env::args().skip(1);
    let mut path = PathBuf::from("../deploy/catalog-crawler.example.json");
    let mut selected = Vec::new();
    let mut parallel = 6usize;
    let mut watch = 0u64;
    let mut probe = None;
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--config" => path = PathBuf::from(args.next().ok_or("Missing config path")?),
            "--source" => selected.push(args.next().ok_or("Missing source ID")?),
            "--parallel" => parallel = args.next().ok_or("Missing worker count")?.parse()?,
            "--watch" => watch = args.next().ok_or("Missing idle interval")?.parse()?,
            "--probe" => probe = Some(args.next().ok_or("Missing product URL")?),
            "--help" => {
                println!(
                    "catalog-crawler [--config FILE] [--source ID ...] [--parallel 1..8] [--watch SECONDS] [--probe URL]"
                );
                println!("Only enabled sources are crawled. Review permission before enabling.");
                return Ok(());
            }
            _ => return Err(format!("Unknown argument: {arg}").into()),
        }
    }

    if !(1..=8).contains(&parallel) || (watch != 0 && watch < 300) {
        return Err("Invalid parallel worker count or idle interval".into());
    }
    let sources = config::load(&path)?;
    let sources: Vec<_> = sources
        .into_iter()
        .filter(|source| source.enabled && (selected.is_empty() || selected.contains(&source.id)))
        .collect();
    if sources.is_empty() {
        return Err(
            "No enabled sources. Enable approved shops in the crawler configuration.".into(),
        );
    }
    // Never run two workers against the same origin.
    let mut origins = HashSet::new();
    for source in &sources {
        let origin = Url::parse(&source.origin)?.origin().ascii_serialization();
        if !origins.insert(origin) {
            return Err("Duplicate enabled origin; use one source per hostname".into());
        }
    }

    if probe.is_some() && (watch != 0 || selected.len() != 1 || sources.len() != 1) {
        return Err("--probe requires one enabled --source and no --watch".into());
    }
    let database_url = std::env::var("DATABASE_URL")?;
    let pool = PgPoolOptions::new()
        .max_connections(12)
        .connect(&database_url)
        .await?;

    // A session-level advisory lock prevents two crawlers running simultaneously.
    let mut lock = pool.acquire().await?;
    let acquired: bool = sqlx::query_scalar("SELECT pg_try_advisory_lock(94706123)")
        .fetch_one(&mut *lock)
        .await?;
    if !acquired {
        return Err("Another crawler is already running".into());
    }

    if let Some(address) = probe {
        return probe_product(&pool, &sources[0], &address).await;
    }

    println!(
        "Crawler: {} sources, {parallel} parallel workers",
        sources.len()
    );
    let mut failures = 0;
    let mut pending: VecDeque<_> = sources
        .into_iter()
        .map(|source| (Instant::now(), source))
        .collect();
    let mut workers = JoinSet::new();

    loop {
        while workers.len() < parallel {
            let Some(position) = pending.iter().position(|(when, _)| *when <= Instant::now())
            else {
                break;
            };
            let (_, source) = pending.remove(position).expect("known queue position");
            let pool = pool.clone();
            workers.spawn(async move {
                let result = crawl(&pool, &source).await;
                (source, result)
            });
        }

        if workers.is_empty() {
            if let Some(when) = pending.iter().map(|(when, _)| *when).min() {
                tokio::time::sleep_until(when).await;
                continue;
            }
            break;
        }

        let (source, result) = workers.join_next().await.expect("active workers")?;
        let has_backlog = match result {
            Ok(has_backlog) => has_backlog,
            Err(error) => {
                eprintln!("[{}] {error}", source.id);
                failures += 1;
                false
            }
        };
        if watch > 0 {
            // Yield the slot to other waiting stores after each batch.
            // Active backlogs continue immediately; idle stores wait.
            let delay = if has_backlog { 0 } else { watch };
            pending.push_back((Instant::now() + Duration::from_secs(delay), source));
            failures = 0;
        }
    }

    sqlx::query("SELECT pg_advisory_unlock(94706123)")
        .execute(&mut *lock)
        .await?;
    if failures > 0 {
        return Err(format!("{failures} source(s) could not be crawled").into());
    }
    Ok(())
}

async fn crawl(pool: &PgPool, source: &Source) -> Result<bool> {
    let source_id = source.source_id();
    if storage::cooling_down(pool, &source_id).await? {
        println!("{}: paused after an access or server error", source.id);
        return Ok(false);
    }
    println!(
        "[{}] starting batch, budget {} requests",
        source.id, source.max_requests
    );
    let site = match Site::open(source).await {
        Ok(site) => site,
        Err(error) => {
            storage::cooldown(pool, &source_id).await?;
            return Err(error);
        }
    };

    let mut seeds = site.sitemap_urls();
    seeds.extend(source.sitemaps.clone());
    if seeds.is_empty() {
        seeds.push(
            Url::parse(&source.origin)?
                .join("/sitemap.xml")?
                .to_string(),
        );
    }
    let seeds = allowed_urls(source, &site, "sitemap", seeds);
    storage::enqueue(pool, &source_id, "sitemap", &seeds, None).await?;
    let (total, due, saved) = storage::counts(pool, &source_id).await?;
    println!(
        "[{}] queue: {total} URLs, {due} due, {saved} stored",
        source.id
    );

    let started = Instant::now();
    let mut downloaded = 0;
    let mut no_product = 0;
    let mut skipped = 0;
    let mut stopped = false;
    let mut discarded = 0;
    let mut imported = 0;

    // Limit individual crawl cycles, not the total number of catalog entries.
    // Unfinished pages remain in the database queue for the next run.
    for attempt in 0..source.max_requests {
        // Alternate discovery and product fetches, rather than downloading
        // every sitemap before fetching the first actual product.
        let prefer_sitemap = attempt % 5 == 0;
        let Some((address, kind)) = storage::next(pool, &source_id, prefer_sitemap).await? else {
            break;
        };
        let Some(url) = source.allowed_url(&address).filter(|url| site.allows(url)) else {
            if kind == "product" {
                storage::remove(pool, &source_id, &address).await?;
            }
            storage::postpone(pool, &source_id, &address, 24).await?;
            continue;
        };
        let excluded = if kind == "sitemap" {
            !sitemap_policy::allows_sitemap(&source_id, &url)
        } else {
            !url_policy::is_candidate(&url)
        };
        if excluded {
            storage::discard(pool, &source_id, &address).await?;
            discarded += 1;
            continue;
        }
        let max_bytes = if kind == "sitemap" {
            MAX_SITEMAP
        } else {
            MAX_PAGE
        };
        downloaded += 1;
        match site.get(&url, max_bytes).await {
            Fetch::Stop(reason) => {
                storage::cooldown(pool, &source_id).await?;
                println!("[{}] {reason}; paused for 24 hours", source.id);
                stopped = true;
                break;
            }
            Fetch::Gone => {
                if kind == "product" {
                    storage::remove(pool, &source_id, &address).await?;
                }
                storage::postpone(pool, &source_id, &address, 168).await?;
            }
            Fetch::Skip(reason) => {
                skipped += 1;
                if skipped <= 3 {
                    println!("[{}] skipped {kind}: {reason}", source.id);
                }
                storage::postpone(pool, &source_id, &address, 24).await?;
            }
            Fetch::Data { bytes, noindex } => {
                if kind == "sitemap" {
                    if let Some((child_kind, urls)) = sitemap::parse(&bytes) {
                        if child_kind == "product"
                            && !sitemap_policy::allows_urlset(&source_id, &url)
                        {
                            println!("[{}] ignoring non-product URL set: {address}", source.id);
                        } else {
                            let urls = allowed_urls(source, &site, child_kind, urls);
                            println!(
                                "[{}] sitemap {address}: {} permitted {child_kind} URLs",
                                source.id,
                                urls.len(),
                            );
                            let origin = (child_kind == "product").then_some(address.as_str());
                            storage::enqueue(pool, &source_id, child_kind, &urls, origin).await?;
                        }
                    } else {
                        println!("[{}] invalid or unsupported sitemap", source.id);
                    }
                    storage::postpone(pool, &source_id, &address, 24).await?;
                } else {
                    if noindex {
                        storage::remove(pool, &source_id, &address).await?;
                    } else if let Ok(page) = std::str::from_utf8(&bytes) {
                        if product::noindex(page) {
                            storage::remove(pool, &source_id, &address).await?;
                        } else if let Some(product) = product::parse(page, &url, &source.currency) {
                            storage::save(pool, source, &address, product).await?;
                            imported += 1;
                            if imported <= 3 {
                                println!("[{}] saved product: {address}", source.id);
                            }
                        } else {
                            no_product += 1;
                            if no_product <= 5 {
                                println!("[{}] no product metadata: {address}", source.id);
                            }
                        }
                    } else {
                        skipped += 1;
                    }
                    storage::postpone(pool, &source_id, &address, source.refresh_hours).await?;
                }
            }
        }
        if downloaded % 20 == 0 || (imported == 1 && downloaded < 20) {
            let rate = downloaded as f64 / started.elapsed().as_secs_f64().max(1.0) * 60.0;
            println!(
                "[{}] {downloaded}/{} requests | {imported} products | {no_product} without product data | {rate:.1} req/min",
                source.id, source.max_requests,
            );
        }
    }
    let (total, due, saved) = storage::counts(pool, &source_id).await?;
    println!(
        "[{}] batch finished: {downloaded} requests, {imported} saved, {no_product} without product data, {skipped} skipped, {discarded} non-product URLs discarded | {saved} stored / {total} URLs, {due} due",
        source.id,
    );
    Ok(!stopped && storage::next(pool, &source_id, false).await?.is_some())
}

fn allowed_urls(source: &Source, site: &Site, kind: &str, urls: Vec<String>) -> Vec<String> {
    let source_id = source.source_id();
    urls.iter()
        .filter_map(|url| source.allowed_url(url))
        .filter(|url| site.allows(url))
        .filter(|url| {
            if kind == "sitemap" {
                sitemap_policy::allows_sitemap(&source_id, url)
            } else {
                url_policy::is_candidate(url)
            }
        })
        .map(|url| url.to_string())
        .collect()
}

/// Test a single real product through the same safety checks as normal crawling.
async fn probe_product(pool: &PgPool, source: &Source, address: &str) -> Result<()> {
    let source_id = source.source_id();
    if storage::cooling_down(pool, &source_id).await? {
        return Err("Source is paused after an access or server error".into());
    }
    let url = source
        .allowed_url(address)
        .ok_or("URL is outside the configured origin")?;
    if !url_policy::is_candidate(&url) {
        return Err("URL is not a product candidate".into());
    }
    let site = match Site::open(source).await {
        Ok(site) => site,
        Err(error) => {
            storage::cooldown(pool, &source_id).await?;
            return Err(error);
        }
    };
    if !site.allows(&url) {
        return Err("URL disallowed by robots.txt".into());
    }
    println!("[{}] testing product: {url}", source.id);
    match site.get(&url, MAX_PAGE).await {
        Fetch::Data { bytes, noindex } => {
            let page = std::str::from_utf8(&bytes)?;
            if noindex || product::noindex(page) {
                return Err("Page has noindex directive".into());
            }
            let item = product::parse(page, &url, &source.currency)
                .ok_or("No supported product metadata found")?;
            println!(
                "Product: {} | price minor: {:?} {} | photo: {}",
                item.title,
                item.price_minor,
                item.currency,
                !item.image_url.is_empty(),
            );
            storage::save(pool, source, url.as_str(), item).await?;
            storage::enqueue(pool, &source_id, "product", &[url.to_string()], None).await?;
            storage::postpone(pool, &source_id, url.as_str(), source.refresh_hours).await?;
            println!("Product saved");
            Ok(())
        }
        Fetch::Stop(reason) => {
            storage::cooldown(pool, &source_id).await?;
            Err(format!("{reason}; source paused for 24 hours").into())
        }
        Fetch::Skip(reason) => Err(reason.into()),
        Fetch::Gone => Err("Product page not found".into()),
    }
}
