"""Discover authorized Awin feeds and normalize their CSV product records."""

import csv
import gzip
import hashlib
import io
import re
import urllib.parse
import zipfile
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP


MARKET_CURRENCIES = {
    "cz": "CZK",
    "sk": "EUR",
    "de": "EUR",
    "gb": "GBP",
    "us": "USD",
}

# Affiliate accounts may contain unrelated content and adult-only campaigns.
# This is a conservative filter, not a guarantee of content classification.
BLOCKED_TERMS = re.compile(
    r"\b(adult|erotic|erotika|erotický|erotické|porn|pornografie|sexshop)\b",
    re.IGNORECASE,
)


def normalized_header(value):
    return re.sub(r"[^a-z0-9]+", "_", value.lower()).strip("_")


def csv_rows(data):
    csv.field_size_limit(2 * 1024 * 1024)
    text = data.decode("utf-8-sig")
    reader = csv.DictReader(io.StringIO(text))
    if not reader.fieldnames:
        raise ValueError("CSV header missing")

    headers = [normalized_header(name) for name in reader.fieldnames]
    if len(set(headers)) != len(headers):
        raise ValueError("Duplicate CSV columns")
    for row in reader:
        if None in row or any(value is None for value in row.values()):
            raise ValueError("Incomplete CSV row")
        yield dict(zip(headers, row.values()))


def feed_list_url(publisher_id, feed_key):
    if not publisher_id.isdigit() or not feed_key.strip():
        raise ValueError("Invalid Awin credentials")
    key = urllib.parse.quote(feed_key, safe="")
    return (
        "https://ui.awin.com/productdata-darwin-download/"
        f"publisher/{publisher_id}/{key}/1/feedList"
    )


def allowed_feed_url(value):
    try:
        parsed = urllib.parse.urlparse(value)
        return (
            parsed.scheme == "https"
            and parsed.hostname in {"productdata.awin.com", "ui.awin.com", "api.awin.com"}
            and parsed.port in (None, 443)
            and not parsed.username
            and not parsed.password
        )
    except ValueError:
        return False


def discover_feeds(data, markets):
    """Use only the active advertiser memberships returned by Awin itself."""
    text = data.decode("utf-8-sig")
    header = next(csv.reader(io.StringIO(text)), [])
    required = {
        "advertiser_id", "advertiser_name", "primary_region",
        "membership_status", "feed_id", "last_imported", "url",
    }
    if not required.issubset({normalized_header(name) for name in header}):
        raise ValueError("Unexpected Awin feed list format")

    sources = {}
    for row in csv_rows(data):
        if row["membership_status"].strip().lower() != "active":
            continue

        country = row["primary_region"].strip().lower()
        if country == "uk":
            country = "gb"
        if country not in markets or country not in MARKET_CURRENCIES:
            continue

        if BLOCKED_TERMS.search(
            " ".join((row["advertiser_name"], row.get("vertical", ""), row.get("feed_name", "")))
        ):
            continue

        advertiser = row["advertiser_id"].strip()
        feed_id = row["feed_id"].strip()
        url = row["url"].strip()
        revision = row["last_imported"].strip()

        if not (advertiser.isdigit() and feed_id.isdigit() and revision):
            continue
        if not allowed_feed_url(url):
            continue

        source_id = f"awin-{advertiser}-{feed_id}-{country}"
        sources[source_id] = {
            "source": source_id,
            "merchant": row["advertiser_name"].strip(),
            "country": country,
            "currency": MARKET_CURRENCIES[country],
            "url": url,
            "revision": revision,
            "format": "csv",
        }
    return list(sources.values())


def unpack_feed(data, limit):
    """Decompress one feed, with a bound on the uncompressed size."""
    if data.startswith(b"\x1f\x8b"):
        with gzip.GzipFile(fileobj=io.BytesIO(data)) as file:
            data = file.read(limit + 1)
    elif data.startswith(b"PK\x03\x04"):
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            files = [item for item in archive.infolist() if not item.is_dir()]
            if len(files) != 1 or files[0].file_size > limit:
                raise ValueError("Expected one bounded feed inside ZIP")
            with archive.open(files[0]) as file:
                data = file.read(limit + 1)

    if len(data) > limit:
        raise ValueError("Uncompressed feed exceeds size limit")
    return data


def product_url(value):
    try:
        parsed = urllib.parse.urlparse(value)
        if (
            parsed.scheme == "https"
            and parsed.hostname
            and "." in parsed.hostname
            and parsed.port in (None, 443)
            and not parsed.username
            and not parsed.password
            and len(value) <= 2048
        ):
            return value
    except ValueError:
        pass
    return ""


def money(raw, currency):
    value = raw.strip()
    match = re.fullmatch(r"([0-9][0-9 .,]*?)(?:\s*([A-Za-z]{3}))?", value)
    if not match:
        return None, currency
    currency = (match.group(2) or currency).upper()
    if currency not in set(MARKET_CURRENCIES.values()):
        return None, None
    try:
        amount = Decimal(match.group(1).replace(" ", "").replace(",", "."))
        if amount.is_finite() and 0 <= amount <= 100_000_000:
            minor = int((amount * 100).quantize(Decimal("1"), rounding=ROUND_HALF_UP))
            return minor, currency
    except (InvalidOperation, ValueError):
        pass
    return None, currency


def parse_csv_products(data, source):
    """Accept legacy Awin CSV and Google Merchant-style CSV columns."""
    rows = {}
    for item in csv_rows(data):
        def field(*names):
            for name in names:
                value = item.get(name, "").strip()
                if value:
                    return value
            return ""

        title = field("product_name", "title", "name")
        category = field("merchant_category", "category_name", "google_product_category", "product_type", "category")
        if not title or BLOCKED_TERMS.search(f"{title} {category}"):
            continue
        if field("adult").lower() in {"yes", "true", "1"}:
            continue

        # Preserve the partner-generated tracking link rather than stripping
        # tracking parameters. Direct merchant links are the fallback.
        link = product_url(field("aw_deep_link", "awin_deep_link", "merchant_deep_link", "deep_link", "link"))
        if not link:
            continue

        image = product_url(field("merchant_image_url", "image_url", "image_link", "aw_image_url"))
        price, currency = money(
            field("search_price", "display_price", "price", "store_price"),
            field("currency") or source["currency"],
        )
        if currency not in set(MARKET_CURRENCIES.values()):
            price, currency = None, source["currency"]

        identity = field("merchant_product_id", "aw_product_id", "product_id", "id") or link
        identifier = hashlib.sha256(f"{source['source']}:{identity}".encode()).hexdigest()

        rows[identifier] = [
            identifier,
            source["source"],
            source["merchant"],
            " ".join(title.split()),
            field("brand_name", "brand", "manufacturer") or None,
            category,
            source["country"],
            currency,
            price,
            image,
            link,
            field("availability", "stock_status", "in_stock") or None,
        ]

    return list(rows.values())
