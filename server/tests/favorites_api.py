"""Live favorites integration checks. Run against a disposable test database."""

import unittest
import profile_api


class FavoritesTests(unittest.TestCase):
    request = profile_api.ProfileTests.request
    register = profile_api.ProfileTests.register

    def test_bookmarks_are_private_and_deduplicated(self):
        owner, _ = self.register("Owner")
        outsider, _ = self.register("Outsider")
        product = {
            "country": "cz",
            "offer": {
                "id": "test-item",
                "title": "Test product",
                "merchant": "Example shop",
                "brand": None,
                "price": None,
                "price_minor": 25000,
                "currency": "CZK",
                "image_url": "",
                "product_url": "https://example.com/product",
                "delivery": None,
            },
        }
        for _ in range(2):
            self.request("PUT", "favorites/products", owner, product, expected=204)
        for merchant in ("Example shop", "EXAMPLE SHOP"):
            self.request("PUT", "favorites/merchants", owner, {
                "country": "cz", "merchant": merchant,
            }, expected=204)

        saved = self.request("GET", "favorites", owner)
        self.assertEqual(len(saved["products"]), 1)
        self.assertEqual(len(saved["merchants"]), 1)
        self.assertEqual(self.request("GET", "favorites", outsider), {
            "products": [], "merchants": [],
        })
        product_path = f"favorites/products/{saved['products'][0]['id']}"
        shop_path = f"favorites/merchants/{saved['merchants'][0]['id']}"
        self.assertEqual(self.request("GET", product_path + "/history", owner), [])
        self.request("GET", product_path + "/history", outsider, expected=404)
        for path in (product_path, shop_path):
            self.request("DELETE", path, outsider, expected=404)
            self.request("DELETE", path, owner, expected=204)

        self.assertEqual(self.request("GET", "favorites", owner), {
            "products": [], "merchants": [],
        })


if __name__ == "__main__":
    unittest.main()
