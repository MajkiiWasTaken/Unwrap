"""Integration test against a running development server with a disposable DB."""

import json
import os
import unittest
from concurrent.futures import ThreadPoolExecutor
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from uuid import uuid4

BASE_URL = os.environ.get(
    "UNWRAP_TEST_URL", "http://127.0.0.1:8080"
).rstrip("/")


class ReservationTests(unittest.TestCase):
    def request(self, method, path, token=None, data=None, expected=200):
        headers = {"Content-Type": "application/json"}
        if token:
            headers["Authorization"] = f"Bearer {token}"

        request = Request(
            f"{BASE_URL}/api/v1/{path}",
            data=json.dumps(data).encode() if data is not None else None,
            headers=headers,
            method=method,
        )
        try:
            with urlopen(request, timeout=30) as response:
                status = response.status
                body = response.read()
        except HTTPError as error:
            status = error.code
            body = error.read()

        if isinstance(expected, tuple):
            self.assertIn(status, expected)
        else:
            self.assertEqual(status, expected, body.decode())

        return status, json.loads(body) if body else None

    def register(self, label):
        _, session = self.request(
            "POST",
            "auth/register",
            data={
                "email": f"{label}-{uuid4().hex}@example.test",
                "display_name": label,
                "password": uuid4().hex,
            },
            expected=201,
        )
        return session["token"], session["user"]["id"]

    def find_wish(self, token, wish_id):
        _, data = self.request("GET", "wishes", token)
        return next(
            (wish for wish in data["wishes"] if wish["id"] == wish_id),
            None,
        )

    def assert_hidden(self, token, wish_id):
        wish = self.find_wish(token, wish_id)
        self.assertIsNotNone(wish)
        self.assertNotIn("reservation", wish)

        # Direct calls must not reveal whether someone has reserved the wish.
        path = f"wishes/{wish_id}/reservation"
        for method, data in [
            ("POST", None),
            ("PUT", {"purchased": True}),
            ("DELETE", None),
        ]:
            _, body = self.request(method, path, token, data, expected=404)
            self.assertEqual(body["error"], "wish_not_found")

    def test_shared_wish_reservation_lifecycle(self):
        creator, _ = self.register("Creator")
        recipient, recipient_id = self.register("Recipient")
        buyer_a, _ = self.register("Buyer A")
        buyer_b, _ = self.register("Buyer B")
        outsider, _ = self.register("Outsider")

        name = f"Reservation test {uuid4().hex}"
        self.request("POST", "families", creator, {"name": name}, 201)
        _, families = self.request("GET", "families", creator)
        family = next(item for item in families if item["name"] == name)
        family_id = family["id"]

        for token in (recipient, buyer_a, buyer_b):
            _, invitation = self.request(
                "POST", f"families/{family_id}/invites", creator
            )
            self.request("POST", "families/join", token, invitation, 204)

        title = f"Shared gift {uuid4().hex}"
        payload = {
            "title": title,
            "note": "",
            "product_url": "",
            "price_minor": 25000,
            "currency": "CZK",
            "family_id": family_id,
            "recipients": [recipient_id],
        }
        self.request("POST", "wishes", creator, payload, 201)
        _, data = self.request("GET", "wishes", creator)
        wish_id = next(
            wish["id"] for wish in data["wishes"] if wish["title"] == title
        )
        path = f"wishes/{wish_id}/reservation"

        # A pending gift is not available even to ordinary family members.
        self.assertIsNone(self.find_wish(buyer_a, wish_id))
        self.request("POST", path, buyer_a, expected=404)
        self.assert_hidden(creator, wish_id)
        self.assert_hidden(recipient, wish_id)

        self.request(
            "POST",
            f"wishes/{wish_id}/decision",
            recipient,
            {"accept": True},
            204,
        )
        self.assertEqual(
            self.find_wish(buyer_a, wish_id)["reservation"]["state"],
            "available",
        )

        # Competing requests may both arrive before the first buyer sees a badge.
        def reserve(token):
            status, _ = self.request(
                "POST", path, token, expected=(201, 409)
            )
            return status

        with ThreadPoolExecutor(max_workers=2) as executor:
            statuses = list(executor.map(reserve, (buyer_a, buyer_b)))

        self.assertEqual(sorted(statuses), [201, 409])
        winner, loser = (
            (buyer_a, buyer_b) if statuses[0] == 201 else (buyer_b, buyer_a)
        )

        self.assertEqual(
            self.find_wish(winner, wish_id)["reservation"],
            {"state": "reserved", "is_mine": True},
        )
        self.assertEqual(
            self.find_wish(loser, wish_id)["reservation"],
            {"state": "reserved", "is_mine": False},
        )
        self.assert_hidden(creator, wish_id)
        self.assert_hidden(recipient, wish_id)
        self.assertIsNone(self.find_wish(outsider, wish_id))
        for method, body in [
            ("POST", None),
            ("PUT", {"purchased": True}),
            ("DELETE", None),
        ]:
            self.request(method, path, outsider, body, 404)

        self.request("PUT", path, loser, {"purchased": True}, 409)
        self.request("DELETE", path, loser, expected=409)

        self.request("PUT", path, winner, {"purchased": True}, 204)
        self.assertEqual(
            self.find_wish(loser, wish_id)["reservation"]["state"],
            "purchased",
        )
        self.assert_hidden(creator, wish_id)
        self.assert_hidden(recipient, wish_id)
        self.request("DELETE", path, winner, expected=409)

        self.request("PUT", path, winner, {"purchased": False}, 204)
        self.request("DELETE", path, winner, expected=204)
        self.assertEqual(
            self.find_wish(loser, wish_id)["reservation"]["state"],
            "available",
        )

        # Membership deletion releases the reservation.
        self.request("POST", path, winner, expected=201)
        self.request("POST", f"families/{family_id}/leave", winner, expected=204)
        self.assertEqual(
            self.find_wish(loser, wish_id)["reservation"]["state"],
            "available",
        )
        self.request("POST", path, winner, expected=404)

        # Moving the wish to private scope must remove the old reservation.
        self.request("POST", path, loser, expected=201)
        payload["family_id"] = None
        payload["recipients"] = []
        self.request("PUT", f"wishes/{wish_id}", creator, payload, 204)
        self.assert_hidden(creator, wish_id)
        self.assertIsNone(self.find_wish(loser, wish_id))
        self.request("POST", path, loser, expected=404)

        # Re-sharing the private wish must not resurrect the old reservation.
        payload["family_id"] = family_id
        self.request("PUT", f"wishes/{wish_id}", creator, payload, 204)
        self.assertEqual(
            self.find_wish(loser, wish_id)["reservation"]["state"],
            "available",
        )

        # A buyer who becomes a recipient loses their reservation silently.
        loser_id = self.request("GET", "me", loser)[1]["id"]
        self.request("POST", path, loser, expected=201)
        payload["recipients"] = [loser_id]
        self.request("PUT", f"wishes/{wish_id}", creator, payload, 204)
        self.assert_hidden(loser, wish_id)
        self.request(
            "POST",
            f"wishes/{wish_id}/decision",
            loser,
            {"accept": True},
            204,
        )
        self.assert_hidden(loser, wish_id)
        self.assertEqual(
            self.find_wish(recipient, wish_id)["reservation"]["state"],
            "available",
        )


if __name__ == "__main__":
    unittest.main()
