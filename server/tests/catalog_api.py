"""Catalog smoke tests against a running development server."""

import json
import os
import unittest
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import urlopen


BASE_URL = os.environ.get(
    "UNWRAP_TEST_URL", "http://127.0.0.1:8080"
).rstrip("/")


class CatalogTests(unittest.TestCase):
    def search(self, expected=200, **filters):
        url = f"{BASE_URL}/api/v1/catalog?{urlencode(filters)}"

        try:
            with urlopen(url, timeout=10) as response:
                status = response.status
                data = json.load(response)
        except HTTPError as error:
            status = error.code
            data = error.read()

        self.assertEqual(status, expected)
        return data

    def test_seed_catalog_and_pagination(self):
        first = self.search()
        second = self.search(page=1)
        first_ids = {product["id"] for product in first["products"]}
        second_ids = {product["id"] for product in second["products"]}

        self.assertEqual(len(first_ids), 20)
        self.assertTrue(first["has_more"])
        self.assertFalse(first_ids & second_ids)
        self.assertIn("Sony", first["brands"])
        self.assertEqual(len(first["categories"]), 7)

        for product in first["products"] + second["products"]:
            if product["is_demo"]:
                self.assertIsNone(product["price_minor"])
                self.assertEqual(product["product_url"], "")

    def test_category_brand_and_bilingual_search(self):
        for phrase in ("sony headphones", "sony sluchátka", "sony sluchatka", "WH-CH720N"):
            data = self.search(
                q=phrase, category="electronics", brand="Sony"
            )
            self.assertEqual(
                [product["id"] for product in data["products"]],
                ["sony-wh-ch720n"],
            )

        empty = self.search(category="beauty", brand="Sony")
        self.assertEqual(empty["products"], [])
        self.assertIn("Sony", empty["brands"])

    def test_search_terms_are_literal(self):
        self.assertEqual(self.search(q="%")["products"], [])
        self.assertEqual(self.search(q="' OR 1=1 --")["products"], [])

    def test_invalid_queries(self):
        self.search(expected=400, q="a" * 121)
        self.search(expected=400, page=501)


if __name__ == "__main__":
    unittest.main()
