use roxmltree::Document;

/// A sitemap index contains sitemap URLs; a URL set contains product candidates.
/// Ignore image/video sitemap extensions and never interpret their loc tags.
pub fn parse(bytes: &[u8]) -> Option<(&'static str, Vec<String>)> {
    let text = std::str::from_utf8(bytes).ok()?;
    let document = Document::parse(text.trim_start_matches('\u{feff}')).ok()?;
    let root = document.root_element();
    let (kind, child_name) = match root.tag_name().name() {
        "sitemapindex" => ("sitemap", "sitemap"),
        "urlset" => ("product", "url"),
        _ => return None,
    };
    let urls = root
        .children()
        .filter(|node| node.is_element() && node.tag_name().name() == child_name)
        .filter_map(|node| {
            node.children()
                .find(|child| child.is_element() && child.tag_name().name() == "loc")?
                .text()
                .map(str::trim)
                .map(str::to_owned)
        })
        .collect();
    Some((kind, urls))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_nested_and_product_sitemaps() {
        let index = br#"<sitemapindex xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
          <sitemap><loc>https://shop.example/products.xml.gz</loc></sitemap>
        </sitemapindex>"#;
        assert_eq!(parse(index).unwrap().0, "sitemap");

        let products = br#"<urlset xmlns:image="urn:image">
          <url><loc>https://shop.example/product?a=1&amp;b=2</loc>
          <image:image><image:loc>https://shop.example/photo.jpg</image:loc></image:image>
          </url>
        </urlset>"#;
        assert_eq!(
            parse(products).unwrap(),
            (
                "product",
                vec!["https://shop.example/product?a=1&b=2".into()],
            )
        );
        assert!(parse(b"<html/>").is_none());
    }
}
