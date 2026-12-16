use std::net::Ipv4Addr;

use reqwest::Url;

/// Only HTTPS, conventional DNS hostnames and the standard HTTPS port.
pub(crate) fn public_url(value: &str) -> Option<Url> {
    let url = Url::parse(value).ok()?;
    let host = url.domain()?;
    if value.len() > 2048
        || url.scheme() != "https"
        || url.port_or_known_default() != Some(443)
        || !url.username().is_empty()
        || url.password().is_some()
        || !host.contains('.')
        || host.ends_with(".localhost")
        || host.ends_with(".local")
        || host.ends_with(".internal")
    {
        return None;
    }
    Some(url)
}

// Deliberately allow only publicly routable IPv4 addresses for this first
// implementation. IPv6-only sites are not fetched. This avoids mapped IPv6
// and other special-purpose address ranges.
pub(crate) fn public_ipv4(ip: Ipv4Addr) -> bool {
    let [a, b, c, _] = ip.octets();
    !(a == 0
        || a == 10
        || a == 127
        || a >= 224
        || (a == 100 && (64..=127).contains(&b))
        || (a == 169 && b == 254)
        || (a == 172 && (16..=31).contains(&b))
        || (a == 192 && b == 168)
        || (a == 192 && b == 0)
        || (a == 192 && b == 88 && c == 99)
        || (a == 198 && (b == 18 || b == 19))
        || (a == 198 && b == 51 && c == 100)
        || (a == 203 && b == 0 && c == 113))
}
