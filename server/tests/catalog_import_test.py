"""Offline fixture tests for both supported product feed formats."""

import importlib.util
import sys
import unittest
from pathlib import Path


SCRIPT = Path(__file__).resolve().parents[2] / "scripts/catalog-import.py"
sys.path.insert(0, str(SCRIPT.parent))
SPEC = importlib.util.spec_from_file_location("catalog_import", SCRIPT)
CATALOG = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CATALOG)

SOURCE = {
    "source": "fixture",
    "merchant": "Example store",
    "country": "cz",
    "currency": "CZK",
}


class CatalogImportTests(unittest.TestCase):
    def test_heureka_feed(self):
        data = b"""<SHOP><SHOPITEM>
            <ITEM_ID>123</ITEM_ID>
            <PRODUCTNAME>Example headphones</PRODUCTNAME>
            <URL>https://example.org/product</URL>
            <IMGURL>https://example.org/photo.jpg</IMGURL>
            <PRICE_VAT>1299.90</PRICE_VAT>
            <MANUFACTURER>Example brand</MANUFACTURER>
            <CATEGORYTEXT>Electronics</CATEGORYTEXT>
        </SHOPITEM></SHOP>"""
        rows = CATALOG.parse_feed(data, SOURCE)
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0][3], "Example headphones")
        self.assertEqual(rows[0][4], "Example brand")
        self.assertEqual(rows[0][8], 129990)
        self.assertEqual(rows[0][9], "https://example.org/photo.jpg")

    def test_google_rss_feed(self):
        data = b"""<rss xmlns:g="http://base.google.com/ns/1.0"><channel>
          <item><g:id>321</g:id><g:title>Example product</g:title>
          <g:link>https://example.org/item</g:link>
          <g:price>1 299.00 EUR</g:price>
          <g:image_link>https://example.org/img</g:image_link></item>
        </channel></rss>"""
        rows = CATALOG.parse_feed(data, SOURCE)
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0][7:9], ["EUR", 129900])

    def test_no_net_price_as_gross(self):
        data = b"""<SHOP><SHOPITEM>
          <PRODUCT>Test</PRODUCT><URL>https://example.org/item</URL>
          <PRICE>100</PRICE>
        </SHOPITEM></SHOP>"""
        self.assertIsNone(CATALOG.parse_feed(data, SOURCE)[0][8])

    def test_missing_link_and_empty_feed(self):
        self.assertEqual(CATALOG.parse_feed(b"<SHOP/>", SOURCE), [])
        self.assertEqual(
            CATALOG.parse_feed(b"<SHOP><SHOPITEM><PRODUCT>x</PRODUCT></SHOPITEM></SHOP>", SOURCE),
            [],
        )


if __name__ == "__main__":
    unittest.main()
