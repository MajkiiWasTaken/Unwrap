use reqwest::Url;

/// Reject obvious editorial, account, and service pages, not entire unknown
/// product categories. The structured-data parser still verifies each candidate.
pub fn is_candidate(url: &Url) -> bool {
    let path = url.path().trim_matches('/');
    if path.is_empty() {
        return false;
    }
    let first = path.split('/').next().unwrap_or("").to_ascii_lowercase();
    if matches!(
        first.as_str(),
        "novinky"
            | "blog"
            | "magazin"
            | "magazine"
            | "articles"
            | "poradna"
            | "clanky"
            | "clanek"
            | "autori"
            | "recepty"
            | "znacky"
            | "kontakt"
            | "kontakty"
            | "obchodni-podminky"
            | "kosik"
            | "cart"
            | "login"
            | "search"
            | "document"
    ) {
        return false;
    }
    let lower = path.to_ascii_lowercase();
    ![
        ".pdf", ".jpg", ".jpeg", ".png", ".webp", ".svg", ".zip", ".xml",
    ]
    .iter()
    .any(|suffix| lower.ends_with(*suffix))
}

/// Merchant-specific hints only change ordering. Unrecognized URL shapes are
/// still eligible unless the general rules explicitly exclude them.
pub fn priority(source_id: &str, url: &Url) -> i16 {
    let segments: Vec<_> = url.path().trim_matches('/').split('/').collect();
    if source_id == "crawl-datart-cz" && segments.len() == 1 {
        return 10;
    }
    if matches!(source_id, "crawl-insportline-cz" | "crawl-insportline-sk")
        && segments.len() >= 2
        && !segments[0].is_empty()
        && segments[0].bytes().all(|byte| byte.is_ascii_digit())
    {
        return 10;
    }
    0
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_editorial_urls_and_prioritizes_product_candidates() {
        let blog = Url::parse("https://www.datart.cz/novinky/blog/recept-pstruh-na-grilu").unwrap();
        let product =
            Url::parse("https://www.datart.cz/pracka-se-susickou-samsung-wd90dg5g34bele-bila")
                .unwrap();
        let used = Url::parse("https://www.datart.cz/bazar/example-product").unwrap();

        assert!(!is_candidate(&blog));
        assert!(is_candidate(&product));
        assert_eq!(priority("crawl-datart-cz", &product), 10);
        assert!(is_candidate(&used));
        assert_eq!(priority("crawl-datart-cz", &used), 0);
    }
}
