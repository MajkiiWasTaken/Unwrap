use reqwest::Url;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SitemapKind {
    Index,
    Products,
    Unknown,
    Excluded,
}

fn filename(url: &Url) -> String {
    url.path()
        .rsplit('/')
        .next()
        .unwrap_or("")
        .to_ascii_lowercase()
}

fn numbered_xml(file: &str, prefix: &str, suffix: &str) -> bool {
    file.strip_prefix(prefix)
        .and_then(|value| value.strip_suffix(suffix))
        .is_some_and(|number| {
            !number.is_empty() && number.bytes().all(|byte| byte.is_ascii_digit())
        })
}

fn hex_xml(file: &str, prefix: &str) -> bool {
    file.strip_prefix(prefix)
        .and_then(|value| value.strip_suffix(".xml"))
        .is_some_and(|value| value.len() == 1 && value.bytes().all(|byte| byte.is_ascii_hexdigit()))
}

/// Exact filename families observed in the merchant's own sitemap index.
/// Do not assume that every sitemap.xml contains only products.
pub fn classify(source: &str, url: &Url) -> SitemapKind {
    use SitemapKind::*;

    let name = filename(url);
    if matches!(
        name.as_str(),
        "sitemap.xml" | "sitemap.xml.gz" | "sitemapindex.xml" | "sitemap-index.xml"
    ) {
        return Index;
    }

    match source {
        "crawl-datart-cz" => {
            if numbered_xml(&name, "sitemap-products-", ".xml") {
                Products
            } else {
                Excluded
            }
        }
        "crawl-4home-cz" => {
            if hex_xml(&name, "sitemap-products-") {
                Products
            } else {
                Excluded
            }
        }
        "crawl-dobrovsky-cz" => {
            if numbered_xml(&name, "sitemap_product", ".xml") {
                Products
            } else {
                Excluded
            }
        }
        "crawl-luxor-cz" => {
            if numbered_xml(&name, "product-sitemap-", ".xml.gz")
                || numbered_xml(&name, "product-sitemap-", ".xml")
            {
                Products
            } else {
                Excluded
            }
        }
        "crawl-tescoma-cz" => match name.as_str() {
            "domain_1_sitemap.xml" => Index,
            "domain_1_sitemap.sellableproducts.xml" => Products,
            _ => Excluded,
        },
        _ => generic(&name),
    }
}

/// For other stores, exclude unmistakable non-product sitemap names.
/// Unclassified maps may still contain useful URLs, so keep them as candidates.
fn generic(name: &str) -> SitemapKind {
    use SitemapKind::*;

    let words: Vec<_> = name
        .split(|character: char| !character.is_ascii_alphabetic())
        .filter(|word| !word.is_empty())
        .collect();
    if words.iter().any(|word| {
        matches!(
            *word,
            "article"
                | "articles"
                | "blog"
                | "blogarticles"
                | "author"
                | "authors"
                | "category"
                | "categories"
                | "brand"
                | "brands"
                | "review"
                | "reviews"
                | "guide"
                | "guides"
                | "microsites"
                | "static"
                | "store"
                | "stores"
                | "shop"
                | "shops"
                | "publisher"
                | "publishers"
                | "image"
                | "images"
                | "soldoutproducts"
                | "booksigning"
        )
    }) {
        return Excluded;
    }
    if words
        .windows(2)
        .any(|pair| pair[0] == "sold" && pair[1] == "out")
    {
        return Excluded;
    }
    if words
        .iter()
        .any(|word| matches!(*word, "product" | "products" | "sellableproducts"))
    {
        Products
    } else {
        Unknown
    }
}

pub fn allows_sitemap(source: &str, url: &Url) -> bool {
    classify(source, url) != SitemapKind::Excluded
}

pub fn allows_urlset(source: &str, url: &Url) -> bool {
    use SitemapKind::*;
    if matches!(
        source,
        "crawl-datart-cz"
            | "crawl-4home-cz"
            | "crawl-dobrovsky-cz"
            | "crawl-luxor-cz"
            | "crawl-tescoma-cz"
    ) {
        // For verified profiles, only the explicitly named product maps
        // may enqueue page URLs. Index maps can only discover child maps.
        classify(source, url) == Products
    } else {
        classify(source, url) != Excluded
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn exact_observed_product_sitemaps() {
        let cases = [
            (
                "crawl-datart-cz",
                "https://www.datart.cz/sitemap/sitemap-products-1.xml",
                true,
            ),
            (
                "crawl-datart-cz",
                "https://www.datart.cz/sitemap/sitemap-product-accessories-1.xml",
                false,
            ),
            (
                "crawl-datart-cz",
                "https://www.datart.cz/sitemap/sitemap-brands-1.xml",
                false,
            ),
            (
                "crawl-4home-cz",
                "https://www.4home.cz/sitemap-products-F.xml",
                true,
            ),
            (
                "crawl-4home-cz",
                "https://www.4home.cz/sitemap-sold-out-products-F.xml",
                false,
            ),
            (
                "crawl-dobrovsky-cz",
                "https://www.knihydobrovsky.cz/sitemap/sitemap_product0.xml",
                true,
            ),
            (
                "crawl-dobrovsky-cz",
                "https://www.knihydobrovsky.cz/sitemap/sitemap_author10.xml",
                false,
            ),
            (
                "crawl-luxor-cz",
                "https://www.luxor.cz/product-sitemap-84.xml.gz",
                true,
            ),
            (
                "crawl-luxor-cz",
                "https://www.luxor.cz/article-sitemap.xml.gz",
                false,
            ),
            (
                "crawl-tescoma-cz",
                "https://www.tescoma.cz/content/sitemaps/domain_1_sitemap.sellableProducts.xml",
                true,
            ),
            (
                "crawl-tescoma-cz",
                "https://www.tescoma.cz/content/sitemaps/domain_1_sitemap_image.products.xml",
                false,
            ),
            (
                "crawl-tescoma-cz",
                "https://www.tescoma.cz/content/sitemaps/domain_1_sitemap.soldOutProducts.xml",
                false,
            ),
        ];
        for (source, address, expected) in cases {
            let url = Url::parse(address).unwrap();
            assert_eq!(allows_urlset(source, &url), expected, "{address}");
            assert_eq!(allows_sitemap(source, &url), expected, "{address}");
        }
    }

    #[test]
    fn index_allowed_for_discovery_but_not_for_known_page_urls() {
        let index = Url::parse("https://www.datart.cz/sitemap/sitemapindex.xml").unwrap();
        assert!(allows_sitemap("crawl-datart-cz", &index));
        assert!(!allows_urlset("crawl-datart-cz", &index));
        assert!(allows_urlset("crawl-unverified", &index));
    }

    #[test]
    fn generic_filters_obvious_nonproduct_maps() {
        let excluded = Url::parse("https://shop.example/sitemap_product_reviews.xml").unwrap();
        let products = Url::parse("https://shop.example/sitemap_products_2.xml").unwrap();
        assert!(!allows_sitemap("crawl-unverified", &excluded));
        assert!(allows_urlset("crawl-unverified", &products));
    }
}
