use reqwest::Url;
use scraper::{ElementRef, Html, Selector};
use serde_json::Value;

use crate::public_network::public_url;

use super::http::is_noindex;

#[derive(Debug)]
pub struct Product {
    pub title: String,
    pub brand: Option<String>,
    pub category: String,
    pub price_minor: Option<i64>,
    pub currency: String,
    pub image_url: String,
    pub availability: Option<String>,
}

fn text(value: &Value) -> Option<String> {
    let value = value
        .as_str()?
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ");
    (!value.is_empty()).then_some(value)
}

fn first(value: &Value) -> &Value {
    value
        .as_array()
        .and_then(|items| items.first())
        .unwrap_or(value)
}

fn type_is_product(value: &Value) -> bool {
    let matches = |kind: &Value| {
        kind.as_str().is_some_and(|kind| {
            matches!(
                kind,
                "Product" | "https://schema.org/Product" | "http://schema.org/Product"
            )
        })
    };
    matches(value)
        || value
            .as_array()
            .is_some_and(|items| items.iter().any(matches))
}

fn collect_products(value: &Value, products: &mut Vec<Value>) {
    match value {
        Value::Array(items) => {
            for item in items {
                collect_products(item, products);
            }
        }
        Value::Object(object) => {
            if object.get("@type").is_some_and(type_is_product) {
                products.push(value.clone());
            } else if let Some(graph) = object.get("@graph") {
                collect_products(graph, products);
            } else if let Some(entity) = object.get("mainEntity") {
                collect_products(entity, products);
            }
        }
        _ => {}
    }
}

fn matches_product_url(item: &Value, url: &Url) -> bool {
    text(&item["url"])
        .or_else(|| text(&item["@id"]))
        .and_then(|value| url.join(&value).ok())
        .is_some_and(|candidate| {
            candidate.origin() == url.origin()
                && candidate.path().trim_end_matches('/') == url.path().trim_end_matches('/')
        })
}

fn minor(value: &Value) -> Option<i64> {
    let amount = value
        .as_f64()
        .or_else(|| value.as_str()?.trim().replace(',', ".").parse::<f64>().ok())?;
    if amount.is_finite() && (0.0..=100_000_000.0).contains(&amount) {
        Some((amount * 100.0).round() as i64)
    } else {
        None
    }
}

fn offer_price(offer: &Value, currency: &str) -> Option<i64> {
    // Only display a price if the page explicitly declares the correct currency.
    if text(&offer["priceCurrency"])?.to_ascii_uppercase() != currency {
        return None;
    }
    minor(&offer["price"]).or_else(|| minor(&offer["lowPrice"]))
}

pub fn noindex(page: &str) -> bool {
    let html = Html::parse_document(page);
    let meta = Selector::parse("meta[name]").expect("static selector");
    html.select(&meta).any(|element| {
        let name = element
            .value()
            .attr("name")
            .unwrap_or("")
            .to_ascii_lowercase();
        matches!(name.as_str(), "robots" | "unwrapcrawler")
            && element.value().attr("content").is_some_and(is_noindex)
    })
}

fn meta(html: &Html, property: &str) -> Option<String> {
    let selector = Selector::parse(&format!("meta[property='{property}']")).ok()?;
    html.select(&selector)
        .find_map(|element| element.value().attr("content"))
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .map(str::to_owned)
}

fn image_url(url: &Url, value: Option<String>) -> String {
    value
        .and_then(|value| url.join(&value).ok())
        .and_then(|url| public_url(url.as_str()))
        .map(|url| url.to_string())
        .unwrap_or_default()
}

fn availability(value: Option<String>) -> Option<String> {
    value.map(|value| value.rsplit('/').next().unwrap_or(&value).to_owned())
}

fn json_product(item: &Value, html: &Html, url: &Url, currency: &str) -> Option<Product> {
    let title = text(&item["name"]).or_else(|| meta(html, "og:title"))?;
    if title.chars().count() > 500 {
        return None;
    }
    let brand = text(&item["brand"]).or_else(|| text(&item["brand"]["name"]));
    let image = first(&item["image"]);
    let image = text(image)
        .or_else(|| text(&image["url"]))
        .or_else(|| text(&image["contentUrl"]))
        .or_else(|| meta(html, "og:image"));
    let offer = first(&item["offers"]);

    Some(Product {
        title,
        brand,
        category: text(&item["category"]).unwrap_or_default(),
        price_minor: offer_price(offer, currency),
        currency: currency.to_owned(),
        image_url: image_url(url, image),
        availability: availability(text(&offer["availability"])),
    })
}

fn open_graph_product(html: &Html, url: &Url, currency: &str) -> Option<Product> {
    // An ordinary og:title is not proof of a product. Require an explicit
    // Open Graph product type before accepting these alternate metadata fields.
    let kind = meta(html, "og:type")?;
    if !matches!(kind.as_str(), "product" | "product.item") {
        return None;
    }
    let title = meta(html, "og:title")?;
    if title.chars().count() > 500 {
        return None;
    }
    let price_currency = meta(html, "product:price:currency");
    let price_minor = if price_currency.as_deref() == Some(currency) {
        meta(html, "product:price:amount").and_then(|value| minor(&Value::String(value)))
    } else {
        None
    };
    Some(Product {
        title,
        brand: meta(html, "product:brand"),
        category: meta(html, "product:category").unwrap_or_default(),
        price_minor,
        currency: currency.to_owned(),
        image_url: image_url(url, meta(html, "og:image")),
        availability: availability(meta(html, "product:availability")),
    })
}

fn micro_value(element: ElementRef<'_>) -> Option<String> {
    let value = ["content", "href", "src", "datetime"]
        .iter()
        .find_map(|attribute| element.value().attr(attribute))
        .map(str::to_owned)
        .unwrap_or_else(|| element.text().collect::<Vec<_>>().join(" "));
    let clean = value.split_whitespace().collect::<Vec<_>>().join(" ");
    (!clean.is_empty()).then_some(clean)
}

fn micro_field(scope: &ElementRef<'_>, name: &str) -> Option<String> {
    let selector = Selector::parse(&format!("[itemprop~='{name}']")).ok()?;
    scope.select(&selector).find_map(micro_value)
}

fn microdata_product(html: &Html, url: &Url, currency: &str) -> Option<Product> {
    let selector = Selector::parse("[itemscope][itemtype]").ok()?;
    let mut products = html.select(&selector).filter(|element| {
        element.value().attr("itemtype").is_some_and(|types| {
            types.split_whitespace().any(|kind| {
                matches!(
                    kind,
                    "https://schema.org/Product" | "http://schema.org/Product"
                )
            })
        })
    });
    let scope = products.next()?;
    // Multiple product cards are not proof that the page represents one product.
    if products.next().is_some() {
        return None;
    }
    let title = micro_field(&scope, "name").or_else(|| meta(html, "og:title"))?;
    if title.chars().count() > 500 {
        return None;
    }
    let actual_currency = micro_field(&scope, "priceCurrency");
    let price_minor = if actual_currency.as_deref() == Some(currency) {
        micro_field(&scope, "price").and_then(|value| minor(&Value::String(value)))
    } else {
        None
    };
    Some(Product {
        title,
        brand: micro_field(&scope, "brand"),
        category: micro_field(&scope, "category").unwrap_or_default(),
        price_minor,
        currency: currency.to_owned(),
        image_url: image_url(
            url,
            micro_field(&scope, "image").or_else(|| meta(html, "og:image")),
        ),
        availability: availability(micro_field(&scope, "availability")),
    })
}

pub fn parse(page: &str, url: &Url, currency: &str) -> Option<Product> {
    if noindex(page) {
        return None;
    }
    let html = Html::parse_document(page);

    let scripts = Selector::parse("script[type='application/ld+json']").ok()?;
    let mut products = Vec::new();
    for script in html.select(&scripts) {
        if let Ok(value) = serde_json::from_str::<Value>(&script.inner_html()) {
            collect_products(&value, &mut products);
        }
    }
    let item = if products.len() == 1 {
        products.first()
    } else {
        let mut matches = products
            .iter()
            .filter(|item| matches_product_url(item, url));
        let first = matches.next();
        if matches.next().is_none() {
            first
        } else {
            None
        }
    };
    item.and_then(|item| json_product(item, &html, url, currency))
        .or_else(|| microdata_product(&html, url, currency))
        .or_else(|| open_graph_product(&html, url, currency))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_microdata_product() {
        let page = r#"<div itemscope itemtype="https://schema.org/Product">
            <h1 itemprop="name">Headphones</h1>
            <meta itemprop="brand" content="Maker">
            <img itemprop="image" src="/headphones.jpg">
            <div itemprop="offers" itemscope itemtype="https://schema.org/Offer">
                <meta itemprop="priceCurrency" content="CZK">
                <meta itemprop="price" content="1499.90">
                <link itemprop="availability" href="https://schema.org/InStock">
            </div></div>"#;
        let url = Url::parse("https://shop.example/item").unwrap();
        let product = parse(page, &url, "CZK").unwrap();
        assert_eq!(product.title, "Headphones");
        assert_eq!(product.price_minor, Some(149990));
        assert_eq!(product.brand.as_deref(), Some("Maker"));
        assert_eq!(product.availability.as_deref(), Some("InStock"));
        assert!(parse(&format!("{page}{page}"), &url, "CZK").is_none());
    }

    #[test]
    fn explicit_open_graph_product() {
        let page = r#"<meta property="og:type" content="product">
            <meta property="og:title" content="Headphones">
            <meta property="product:price:amount" content="1499.90">
            <meta property="product:price:currency" content="CZK">
            <meta property="og:image" content="/photo.jpg">"#;
        let url = Url::parse("https://shop.example/item").unwrap();
        let product = parse(page, &url, "CZK").unwrap();
        assert_eq!(product.price_minor, Some(149990));
        assert_eq!(product.image_url, "https://shop.example/photo.jpg");
        assert!(
            parse(
                &page.replace("content=\"product\"", "content=\"website\""),
                &url,
                "CZK"
            )
            .is_none()
        );
    }

    #[test]
    fn product_with_brand_price_and_image() {
        let page = r#"<script type="application/ld+json">
          {"@graph":[{"@type":"WebPage"},{"@type":"Product","name":"Board game",
          "brand":{"name":"Maker"},"image":["/game.jpg"],"category":"Games",
          "offers":{"price":"499.90","priceCurrency":"CZK","availability":"https://schema.org/InStock"}}]}
          </script>"#;
        let url = Url::parse("https://shop.example/game").unwrap();
        let product = parse(page, &url, "CZK").unwrap();
        assert_eq!(product.title, "Board game");
        assert_eq!(product.brand.as_deref(), Some("Maker"));
        assert_eq!(product.price_minor, Some(49990));
        assert_eq!(product.image_url, "https://shop.example/game.jpg");
        assert_eq!(product.availability.as_deref(), Some("InStock"));
        assert_eq!(parse(page, &url, "EUR").unwrap().price_minor, None);
        assert!(parse("<title>Category</title>", &url, "CZK").is_none());
        assert!(
            parse(
                &format!("<meta name='robots' content='noindex'>{page}"),
                &url,
                "CZK"
            )
            .is_none()
        );
    }
}
