#!/usr/bin/env python3
"""Import authorized merchant feeds and rebuild the local search index."""

import argparse
import fcntl
import os
import csv
import hashlib
import io
import json
import re
import shutil
import subprocess
import sys
import time
import urllib.request
import uuid
import xml.etree.ElementTree as ET
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from itertools import islice
from pathlib import Path
from urllib.parse import urlparse

from catalog_awin import (
    discover_feeds,
    feed_list_url,
    parse_csv_products,
    unpack_feed,
)

ROOT = Path(__file__).resolve().parents[1]
ENV = ROOT / "deploy/.env"
COMPOSE = ROOT / "deploy/compose.auth.yml"
MAX_FEED_BYTES = 250 * 1024 * 1024
BATCH_SIZE = 2000
COUNTRIES = {"cz", "sk", "de", "gb", "us"}
CURRENCIES = {"CZK", "EUR", "GBP", "USD"}


def env_value(name):
    value = os.environ.get(name)
    if value:
        return value
    for line in reversed(ENV.read_text().splitlines()):
        if line.startswith(name + "="):
            return line.split("=", 1)[1].strip()
    raise ValueError(f"{name} missing from deploy/.env")


class CatalogDatabaseError(RuntimeError):
    """Database access failed without exposing connection secrets."""


def psql_connection():
    # Prefer the local PostgreSQL client. The database is already published
    # on loopback, so long-running index updates do not need Docker or sudo.
    options = [
        "-X", "-w", "-U", "unwrap", "-d", "unwrap",
        "-v", "ON_ERROR_STOP=1",
    ]
    if shutil.which("psql"):
        environment = dict(os.environ)
        environment["PGPASSWORD"] = env_value("UNWRAP_DB_PASSWORD")
        environment["PGCONNECT_TIMEOUT"] = "10"
        command = [
            "psql", "-h", os.environ.get("UNWRAP_DB_HOST", "127.0.0.1"),
            "-p", os.environ.get("UNWRAP_DB_PORT", "5433"),
        ]
        return command + options, environment

    # Keep Docker support for machines with password-free Docker access.
    if shutil.which("docker"):
        result = subprocess.run(
            ["docker", "info"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        if result.returncode == 0:
            command = [
                "docker", "compose", "--env-file", str(ENV),
                "-f", str(COMPOSE), "exec", "-T", "postgres", "psql",
            ]
            return command + options, None

    raise CatalogDatabaseError(
        "Install the local PostgreSQL client (psql) or use Docker with "
        "existing user access. Background updates never request sudo."
    )


def run_psql(arguments, **kwargs):
    command, environment = psql_connection()
    try:
        return subprocess.run(
            command + arguments, env=environment, **kwargs,
        )
    except subprocess.CalledProcessError as error:
        # Do not log the full command or SQL data.
        raise CatalogDatabaseError(
            f"PostgreSQL command failed (exit {error.returncode}). "
            "Check that the database is running and deploy/.env is correct."
        ) from error


def clean(text):
    return " ".join((text or "").split())


def https_url(value):
    parsed = urlparse(value)
    try:
        valid = (
            parsed.scheme == "https"
            and parsed.hostname
            and "." in parsed.hostname
            and not parsed.username
            and not parsed.password
            and parsed.port in (None, 443)
            and len(value) <= 2048
        )
    except ValueError:
        valid = False
    return value if valid else ""


def to_minor(value):
    try:
        amount = Decimal(value.replace(",", "."))
        if amount.is_finite() and 0 <= amount <= 100_000_000:
            return int((amount * 100).quantize(Decimal("1"), rounding=ROUND_HALF_UP))
    except (InvalidOperation, ValueError):
        pass
    return None


def fields(element):
    # Heureka/Zboží use uppercase tags; Google Merchant uses namespaces.
    return {
        child.tag.rsplit("}", 1)[-1].upper(): clean(child.text)
        for child in element
        if child.text
    }


def parse_feed(data, source):
    if b"<!DOCTYPE" in data.upper() or b"\x00" in data:
        raise ValueError("Unsupported XML encoding or DTD")
    rows = {}
    for _, element in ET.iterparse(io.BytesIO(data), events=("end",)):
        tag = element.tag.rsplit("}", 1)[-1].upper()
        if tag not in ("SHOPITEM", "ITEM", "ENTRY"):
            continue

        field = fields(element)
        title = field.get("PRODUCTNAME") or field.get("PRODUCT") or field.get("TITLE")
        link = https_url(field.get("URL") or field.get("LINK") or "")
        if not title or not link:
            element.clear()
            continue

        image = https_url(field.get("IMGURL") or field.get("IMAGE_LINK") or "")
        # Heureka's PRICE may exclude VAT; do not treat it as a gross price.
        raw_price = field.get("PRICE_VAT") or (
            field.get("PRICE", "") if tag in ("ITEM", "ENTRY") else ""
        )
        match = re.fullmatch(r"([0-9][0-9 .,]*?)(?:\s*([A-Za-z]{3}))?", raw_price)
        currency = source["currency"]
        price = None
        if match:
            currency = (match.group(2) or currency).upper()
            if currency in CURRENCIES:
                price = to_minor(match.group(1).replace(" ", ""))
            else:
                currency = source["currency"]

        identity = field.get("ITEM_ID") or field.get("ID") or link
        identifier = hashlib.sha256(
            f"{source['source']}:{identity}".encode()
        ).hexdigest()

        rows[identifier] = [
            identifier,
            source["source"],
            source["merchant"],
            title,
            field.get("MANUFACTURER") or field.get("BRAND") or None,
            field.get("CATEGORYTEXT") or field.get("GOOGLE_PRODUCT_CATEGORY") or "",
            source["country"],
            currency,
            price,
            image,
            link,
            field.get("AVAILABILITY") or field.get("DELIVERY_DATE") or None,
        ]
        element.clear()

    return list(rows.values())


def read_feed(location):
    if location.startswith("https://"):
        # Only an administrator-configured feed can be downloaded by this CLI.
        request = urllib.request.Request(
            location, headers={"User-Agent": "Unwrap/0.7.3 catalog importer"}
        )
        with urllib.request.urlopen(request, timeout=90) as response:
            data = response.read(MAX_FEED_BYTES + 1)
    else:
        with Path(location).expanduser().open("rb") as file:
            data = file.read(MAX_FEED_BYTES + 1)
    if len(data) > MAX_FEED_BYTES:
        raise ValueError("Feed exceeds the configured size limit")
    return unpack_feed(data, MAX_FEED_BYTES)


def validate_source(source):
    if not re.fullmatch(r"[a-z0-9_-]{1,80}", source["source"]):
        raise ValueError("Invalid source identifier")
    if not source["merchant"].strip():
        raise ValueError("Merchant name is required")
    if source["country"] not in COUNTRIES or source["currency"] not in CURRENCIES:
        raise ValueError("Unsupported market or currency")


def save_feed(source, rows):
    # A failed or empty download must not erase the existing merchant catalog.
    if not rows:
        raise ValueError("Feed has no valid products; existing products kept")

    buffer = io.StringIO()
    buffer.write("BEGIN;\n")
    buffer.write("DELETE FROM merchant_offers WHERE source_id = :'source_id';\n")
    buffer.write(
        "COPY merchant_offers(id,source_id,merchant,title,brand,category,"
        "country,currency,price_minor,image_url,product_url,delivery) "
        "FROM STDIN WITH (FORMAT csv, NULL '\\N');\n"
    )
    writer = csv.writer(buffer, lineterminator="\n", quoting=csv.QUOTE_MINIMAL)
    writer.writerows(
        [["\\N" if value is None else value for value in row] for row in rows]
    )
    buffer.write("\\.\n")
    arguments = ["-q", "-v", f"source_id={source['source']}"]
    if source.get("revision"):
        buffer.write("""
            INSERT INTO catalog_feed_revisions (source_id, revision)
            VALUES (:'source_id', :'revision')
            ON CONFLICT (source_id) DO UPDATE
                SET revision = EXCLUDED.revision, imported_at = now();
        """)
        arguments.extend(["-v", f"revision={source['revision']}"])
    buffer.write("COMMIT;\n")
    run_psql(
        arguments,
        input=buffer.getvalue(), text=True, check=True,
    )


class SearchIndex:
    def __init__(self):
        self.address = os.environ.get("UNWRAP_MEILI_URL", "http://127.0.0.1:7700").rstrip("/")
        self.key = env_value("UNWRAP_MEILI_KEY")

    def request(self, method, path, data=None):
        request = urllib.request.Request(
            self.address + path,
            data=json.dumps(data).encode() if data is not None else None,
            method=method,
            headers={
                "Authorization": f"Bearer {self.key}",
                "Content-Type": "application/json",
            },
        )
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.load(response)

    def task(self, method, path, data=None):
        task = self.request(method, path, data)["taskUid"]
        deadline = time.monotonic() + 1800
        while time.monotonic() < deadline:
            status = self.request("GET", f"/tasks/{task}")
            if status["status"] == "succeeded":
                return
            if status["status"] in ("failed", "canceled"):
                raise RuntimeError(f"Meilisearch task {task} failed")
            time.sleep(0.5)
        raise TimeoutError(f"Meilisearch task {task} timed out")

    def ensure_index(self, uid):
        from urllib.error import HTTPError

        try:
            self.request("GET", f"/indexes/{uid}")
        except HTTPError as error:
            if error.code != 404:
                raise
            self.task("POST", "/indexes", {"uid": uid, "primaryKey": "id"})

    def sync_crawler(self):
        # If the search index was deleted or never created, restore all offers.
        from urllib.error import HTTPError

        try:
            self.request("GET", "/indexes/offers")
        except HTTPError as error:
            if error.code != 404:
                raise
            self.rebuild()

        query = """
            SELECT jsonb_build_object(
                'id', c.id, 'revision', c.revision,
                'offer', CASE WHEN o.id IS NULL THEN NULL ELSE
                    jsonb_build_object(
                        'id', o.id, 'title', o.title, 'merchant', o.merchant,
                        'brand', o.brand, 'category', o.category,
                        'country', o.country, 'currency', o.currency,
                        'price_minor', o.price_minor, 'image_url', o.image_url,
                        'product_url', o.product_url, 'delivery', o.delivery
                    ) END
            )
            FROM catalog_crawl_index_changes c
            LEFT JOIN merchant_offers o ON o.id = c.id
            ORDER BY c.revision
            LIMIT 250
        """
        # Bound each sync cycle; a persistent outbox preserves the remainder.
        for _ in range(20):
            result = run_psql(
                ["-At", "-c", query],
                text=True, capture_output=True, check=True,
            )
            changes = [json.loads(line) for line in result.stdout.splitlines()]
            if not changes:
                return

            offers = [change["offer"] for change in changes if change["offer"] is not None]
            removed = [change["id"] for change in changes if change["offer"] is None]
            if offers:
                self.task("POST", "/indexes/offers/documents", offers)
            if removed:
                self.task("POST", "/indexes/offers/documents/delete-batch", removed)

            # Acknowledge only revisions successfully indexed. If the crawler
            # updates an offer concurrently, its newer revision stays queued.
            acknowledged = json.dumps([
                {"id": change["id"], "revision": change["revision"]}
                for change in changes
            ])
            sql = """
                DELETE FROM catalog_crawl_index_changes c
                USING jsonb_to_recordset(:'changes'::jsonb) AS a(id text, revision bigint)
                WHERE c.id = a.id AND c.revision = a.revision;
            """
            run_psql(
                ["-q", "-v", f"changes={acknowledged}"],
                input=sql, text=True, check=True,
            )
            print(f"Search index: {len(offers)} updated, {len(removed)} removed", flush=True)

    def rebuild(self):
        # Build a new index, then swap atomically. Searches remain available
        # while products are refreshed, and deleted products disappear.
        staging = "offers_build_" + uuid.uuid4().hex[:12]
        self.ensure_index("offers")
        self.ensure_index(staging)
        try:
            self.task("PATCH", f"/indexes/{staging}/settings", {
                "searchableAttributes": ["title", "brand", "category", "merchant"],
                "filterableAttributes": ["country", "brand", "category"],
                "pagination": {"maxTotalHits": 10000},
            })

            query = """
                SELECT row_to_json(offer)
                FROM (
                    SELECT id, title, merchant, brand, category, country,
                           currency, price_minor, image_url, product_url, delivery
                    FROM merchant_offers
                    ORDER BY id
                ) offer
            """
            command, environment = psql_connection()
            with subprocess.Popen(
                command + ["-At", "-c", query], env=environment,
                stdout=subprocess.PIPE, text=True,
            ) as process:
                while True:
                    batch = list(islice(process.stdout, BATCH_SIZE))
                    if not batch:
                        break
                    self.task("POST", f"/indexes/{staging}/documents", [
                        json.loads(line) for line in batch
                    ])
                if process.wait():
                    raise RuntimeError("Could not read the catalog database")

            self.task("POST", "/swap-indexes", [{"indexes": ["offers", staging]}])
        finally:
            # After a successful swap, staging is the old index.
            self.task("DELETE", f"/indexes/{staging}")


def imported_revisions():
    arguments = [
        "-At", "-c",
        "SELECT row_to_json(r) FROM catalog_feed_revisions r",
    ]
    result = run_psql(arguments, text=True, capture_output=True, check=True)
    records = [json.loads(line) for line in result.stdout.splitlines()]
    return {record["source_id"]: record["revision"] for record in records}


def awin_sources(markets):
    publisher_id = env_value("AWIN_PUBLISHER_ID")
    feed_key = env_value("AWIN_FEED_KEY")
    listing = read_feed(feed_list_url(publisher_id, feed_key))
    return discover_feeds(listing, markets)


def import_source(source):
    validate_source(source)
    data = read_feed(source["url"])
    if source.get("format", "xml") == "csv":
        rows = parse_csv_products(data, source)
    else:
        rows = parse_feed(data, source)
    save_feed(source, rows)
    print(f"{source['source']}: {len(rows)} products imported", flush=True)


def prune_revoked_awin_feeds(sources):
    # A successfully parsed feed list is authoritative for the memberships
    # supported by this importer. Keep unrelated manually imported sources.
    ids = json.dumps([source["source"] for source in sources])
    sql = """
        BEGIN;
        CREATE TEMP TABLE allowed_awin_sources AS
            SELECT jsonb_array_elements_text(:'sources'::jsonb) AS source_id;
        DELETE FROM merchant_offers
        WHERE source_id LIKE 'awin-%'
            AND NOT EXISTS (
                SELECT 1 FROM allowed_awin_sources a
                WHERE a.source_id = merchant_offers.source_id
            );
        DELETE FROM catalog_feed_revisions
        WHERE source_id LIKE 'awin-%'
            AND NOT EXISTS (
                SELECT 1 FROM allowed_awin_sources a
                WHERE a.source_id = catalog_feed_revisions.source_id
            );
        COMMIT;
    """
    run_psql(
        ["-q", "-v", f"sources={ids}"],
        input=sql, text=True, check=True,
    )


def refresh(args, force_rebuild=False):
    failures = 0
    updated = False
    configured = json.loads(args.config.read_text()) if args.config else []
    sources = [source for source in configured if source.get("enabled", True)]
    if any(not source.get("url") for source in sources):
        raise ValueError("Enabled feed requires a URL")
    if args.awin:
        try:
            discovered = awin_sources(set(args.markets.split(",")))
            print(f"Awin: {len(discovered)} active feeds in selected markets")
            revisions = imported_revisions()
            authorized_ids = {source["source"] for source in discovered}
            revoked_ids = {
                source_id for source_id in revisions
                if source_id.startswith("awin-") and source_id not in authorized_ids
            }
            if args.prune and revoked_ids:
                prune_revoked_awin_feeds(discovered)
                updated = True
            changed = [
                source for source in discovered
                if revisions.get(source["source"]) != source["revision"]
            ]
            print(f"Awin: {len(changed)} feeds need updating")
            sources.extend(changed)
        except Exception as error:
            failures += 1
            print(f"Awin discovery failed ({type(error).__name__})", file=sys.stderr)

    for source in sources:
        try:
            import_source(source)
            updated = True
        except Exception as error:
            failures += 1
            # A partner URL may contain a private token; do not log it.
            print(f"{source.get('source', 'unknown')}: refresh failed ({type(error).__name__})", file=sys.stderr)

    # Rebuild even after a previous interrupted indexing run when requested.
    if updated or force_rebuild or args.reindex or not args.watch:
        SearchIndex().rebuild()
        print("Catalog index updated", flush=True)

    return failures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, help="JSON file of authorized feeds")
    parser.add_argument("--awin", action="store_true", help="Discover all active Awin feeds")
    parser.add_argument("--awin-list", action="store_true", help="List authorized merchants without importing")
    parser.add_argument("--markets", default="cz,sk,de,gb,us", help="Comma-separated Awin markets")
    parser.add_argument("--prune", action="store_true", help="Remove Awin feeds missing from the current authorized listing")
    parser.add_argument("--reindex", action="store_true", help="Rebuild from PostgreSQL")
    parser.add_argument("--sync-crawler", action="store_true", help="Publish pending crawler changes")
    parser.add_argument("--watch", type=int, default=0, help="Refresh interval in seconds")
    args = parser.parse_args()
    if not (args.config or args.awin or args.awin_list or args.reindex or args.sync_crawler):
        parser.error("Provide --config, --awin, --awin-list, --reindex or --sync-crawler")
    if args.sync_crawler and (args.config or args.awin or args.awin_list or args.reindex):
        parser.error("--sync-crawler is a separate operation")
    minimum = 30 if args.sync_crawler else 300
    if args.watch and args.watch < minimum:
        parser.error(f"Refresh interval must be at least {minimum} seconds")
    if args.prune and not args.awin:
        parser.error("--prune needs --awin")
    markets = {item.strip().lower() for item in args.markets.split(",")}
    if not markets or not markets.issubset(COUNTRIES):
        parser.error("Unsupported market; choose cz,sk,de,gb,us")
    args.markets = ",".join(sorted(markets))
    if args.awin_list:
        try:
            sources = awin_sources(set(args.markets.split(",")))
            for source in sources:
                print(f"{source['country'].upper()} {source['merchant']} ({source['source']})")
            print(f"Total: {len(sources)} active feeds")
        except Exception as error:
            print(f"Awin listing failed ({type(error).__name__})", file=sys.stderr)
            raise SystemExit(1)
        return

    # Lock only during a publication, not during the idle sleep. Feed rebuilds
    # and incremental crawler synchronization must never overlap.
    os.umask(0o077)
    force_rebuild = True
    while True:
        lock_path = Path(os.environ.get(
            "UNWRAP_CATALOG_LOCK", str(ROOT / "deploy/.env.catalog.lock")
        ))
        with lock_path.open("a") as lock:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                print("Another catalog publication is running", flush=True)
                if not args.watch:
                    raise SystemExit(1)
            else:
                try:
                    if args.sync_crawler:
                        SearchIndex().sync_crawler()
                    else:
                        failures = refresh(args, force_rebuild)
                        force_rebuild = False
                        if failures and not args.watch:
                            raise SystemExit(1)
                except Exception as error:
                    force_rebuild = True
                    message = str(error) if isinstance(error, CatalogDatabaseError) else type(error).__name__
                    print(f"Catalog refresh failed: {message}", file=sys.stderr, flush=True)
                    if not args.watch:
                        raise SystemExit(1)

        if not args.watch:
            break
        time.sleep(args.watch)


if __name__ == "__main__":
    main()
