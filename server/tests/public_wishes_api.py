"""Live cross-family wishlist tests (use a disposable development database)."""

import unittest
from concurrent.futures import ThreadPoolExecutor
import reservations_api


class PublicWishTests(unittest.TestCase):
    request = reservations_api.ReservationTests.request
    register = reservations_api.ReservationTests.register
    find_wish = reservations_api.ReservationTests.find_wish
    assert_hidden = reservations_api.ReservationTests.assert_hidden

    def family(self, owner, name, members):
        self.request("POST", "families", owner, {"name": name}, 201)
        _, families = self.request("GET", "families", owner)
        family = next(f for f in families if f["name"] == name)
        for token in members:
            _, invite = self.request("POST", f"families/{family['id']}/invites", owner)
            self.request("POST", "families/join", token, invite, 204)
        return family["id"]

    def test_public_wish_cross_family_access_and_reservations(self):
        owner, _ = self.register("Owner")
        a, _ = self.register("Buyer A")
        b, _ = self.register("Buyer B")
        outsider, _ = self.register("Outsider")
        family_a = self.family(owner, "Family A", [a])
        family_b = self.family(owner, "Family B", [b])
        payload = {
            "title": "Public test wish", "note": "", "product_url": "",
            "price_minor": 25000, "currency": "CZK", "public_shared": True,
            "family_id": None, "recipients": [],
        }
        self.request("POST", "wishes", owner, payload, 201)
        _, wishes = self.request("GET", "wishes", owner)
        wish_id = wishes["wishes"][0]["id"]
        self.assertTrue(self.find_wish(a, wish_id)["public_shared"])
        self.assertTrue(self.find_wish(b, wish_id)["public_shared"])
        self.assertIsNone(self.find_wish(outsider, wish_id))
        self.assert_hidden(owner, wish_id)

        # A buyer in two families still sees a single gift and notification.
        _, invite = self.request("POST", f"families/{family_b}/invites", owner)
        self.request("POST", "families/join", a, invite, 204)
        _, wishes = self.request("GET", "wishes", a)
        self.assertEqual(len([w for w in wishes["wishes"] if w["id"] == wish_id]), 1)
        _, inbox = self.request("GET", "notifications", a)
        self.assertEqual(len([n for n in inbox["notifications"] if n["wish_id"] == wish_id]), 1)

        path = f"wishes/{wish_id}/reservation"
        with ThreadPoolExecutor(max_workers=2) as executor:
            statuses = list(executor.map(
                lambda token: self.request("POST", path, token, expected=(201, 409))[0],
                [a, b],
            ))
        self.assertEqual(sorted(statuses), [201, 409])
        self.assert_hidden(owner, wish_id)
        winner = a if statuses[0] == 201 else b
        self.request("DELETE", path, winner, expected=204)

        self.request("POST", path, a, expected=201)
        self.request("POST", f"families/{family_a}/leave", a, expected=204)
        # Another shared family remains, so the reservation must survive.
        self.assertTrue(self.find_wish(a, wish_id)["reservation"]["is_mine"])
        self.request("POST", f"families/{family_b}/leave", a, expected=204)
        self.assertIsNone(self.find_wish(a, wish_id))
        self.assertEqual(self.find_wish(b, wish_id)["reservation"]["state"], "available")

        # Switching to private does not leave visible notifications or reservations.
        self.request("POST", path, b, expected=201)
        payload["public_shared"] = False
        self.request("PUT", f"wishes/{wish_id}", owner, payload, 204)
        self.assertIsNone(self.find_wish(b, wish_id))
        self.request("POST", path, b, expected=404)


if __name__ == "__main__":
    unittest.main()
