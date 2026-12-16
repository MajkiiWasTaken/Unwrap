"""Offline regression tests for Awin feed discovery and normalization."""

import gzip
import io
import sys
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))

from catalog_awin import discover_feeds, feed_list_url, parse_csv_products, unpack_feed


LIST = b"""Advertiser ID,Advertiser Name,Primary Region,Membership Status,Feed ID,Last Imported,URL
100,Example Store,CZ,active,20,2026-12-01,https://productdata.awin.com/datafeed/download/key
101,Pending Store,CZ,pending,21,2026-12-01,https://productdata.awin.com/datafeed/download/key
102,Other Market,FR,active,22,2026-12-01,https://productdata.awin.com/datafeed/download/key
103,Example UK,UK,active,23,2026-12-01,https://productdata.awin.com/datafeed/download/key
104,Bad URL,CZ,active,24,2026-12-01,https://example.org/feed
"""


class AwinTests(unittest.TestCase):
    def test_only_active_selected_markets(self):
        sources = discover_feeds(LIST, {"cz", "gb"})
        self.assertEqual([source["source"] for source in sources], [
            "awin-100-20-cz",
            "awin-103-23-gb",
        ])
        self.assertEqual(sources[0]["revision"], "2026-12-01")

    def test_invalid_listing(self):
        with self.assertRaises(ValueError):
            discover_feeds(b"not,a,listing", {"cz"})

    def test_url(self):
        self.assertEqual(
            feed_list_url("123", "key"),
            "https://ui.awin.com/productdata-darwin-download/publisher/123/key/1/feedList",
        )

    def test_product_price_picture_brand(self):
        source = discover_feeds(LIST, {"cz"})[0]
        data = b"""merchant_product_id,product_name,aw_deep_link,merchant_image_url,search_price,currency,brand_name,merchant_category
1,Headphones,https://example.org/item,https://example.org/photo,1999.90,CZK,Example,Electronics
"""
        item = parse_csv_products(data, source)[0]
        self.assertEqual(item[3:9], [
            "Headphones", "Example", "Electronics", "cz", "CZK", 199990,
        ])
        self.assertEqual(item[9], "https://example.org/photo")

    def test_google_product_columns(self):
        source = discover_feeds(LIST, {"cz"})[0]
        data = b"""id,title,link,image_link,price,brand
1,Board game,https://example.org/item,https://example.org/photo,19.99 EUR,Example
"""
        row = parse_csv_products(data, source)[0]
        self.assertEqual(row[7:9], ["EUR", 1999])

    def test_compression(self):
        self.assertEqual(unpack_feed(gzip.compress(LIST), 10000), LIST)
        buffer = io.BytesIO()
        with zipfile.ZipFile(buffer, "w") as archive:
            archive.writestr("feed.csv", LIST)
        self.assertEqual(unpack_feed(buffer.getvalue(), 10000), LIST)
        with self.assertRaises(ValueError):
            unpack_feed(gzip.compress(LIST), 10)


if __name__ == "__main__":
    unittest.main()
