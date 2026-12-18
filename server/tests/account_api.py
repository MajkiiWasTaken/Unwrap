"""Live account-deletion and ownership transfer integration test."""

import unittest
from uuid import uuid4
import reservations_api


class AccountTests(unittest.TestCase):
    request = reservations_api.ReservationTests.request
    register = reservations_api.ReservationTests.register

    def test_password_confirmation_and_family_transfer(self):
        email = f"{uuid4().hex}@example.test"
        password = uuid4().hex
        _, owner = self.request("POST", "auth/register", data={
            "email": email, "display_name": "Owner", "password": password,
        }, expected=201)
        token = owner["token"]
        member, member_id = self.register("Member")
        self.request("POST", "families", token, {"name": "Shared family"}, 201)
        _, families = self.request("GET", "families", token)
        family = families[0]["id"]
        _, invite = self.request("POST", f"families/{family}/invites", token)
        self.request("POST", "families/join", member, invite, 204)

        path = "auth/delete-account"
        self.request("POST", path, token, {"password": "wrong"}, 401)
        self.request("POST", path, token, {"password": password}, 409)
        self.request("GET", "me", token)

        self.request("POST", "wishes", member, {
            "title": "Member gift", "note": "", "product_url": "",
            "currency": "CZK", "price_minor": 100, "family_id": family,
            "recipients": [],
        }, 201)
        self.request("POST", path, token, {
            "password": password,
            "successors": {family: member_id},
        }, 204)
        self.request("GET", "me", token, expected=401)
        self.request("POST", "auth/login", data={
            "email": email, "password": password,
        }, expected=401)

        _, remaining = self.request("GET", "families", member)
        self.assertTrue(remaining[0]["is_owner"])
        self.assertEqual(len(remaining[0]["members"]), 1)
        _, wishes = self.request("GET", "wishes", member)
        self.assertTrue(any(w["title"] == "Member gift" for w in wishes["wishes"]))

    def test_login_guess_limit(self):
        email = f"{uuid4().hex}@example.test"
        password = uuid4().hex
        self.request("POST", "auth/register", data={
            "email": email, "display_name": "Rate limit test", "password": password,
        }, expected=201)
        for _ in range(10):
            self.request("POST", "auth/login", data={
                "email": email, "password": "wrong",
            }, expected=401)
        self.request("POST", "auth/login", data={
            "email": email, "password": password,
        }, expected=429)


if __name__ == "__main__":
    unittest.main()
