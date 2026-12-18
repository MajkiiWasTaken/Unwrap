"""Live tests for family owner permissions and short invitation codes.

Run against a migrated test database, not production.
"""
import unittest
from profile_api import ProfileTests


class FamilyTests(ProfileTests):
    def test_owner_management_and_short_codes(self):
        owner, owner_id = self.register("Owner")
        member, member_id = self.register("Member")
        other, _ = self.register("Outsider")

        self.request("POST", "families", owner, {"name": "Original"}, expected=201)
        family = self.request("GET", "families", owner)[0]
        path = f"families/{family['id']}"

        self.request("PUT", path, other, {"name": "Forbidden"}, expected=403)
        self.request("PUT", path, owner, {"name": "Renamed"}, expected=204)
        self.assertEqual(self.request("GET", "families", owner)[0]["name"], "Renamed")

        first = self.request("POST", f"{path}/invites", owner)["code"]
        second = self.request("POST", f"{path}/invites", owner)["code"]
        self.assertRegex(first, r"^[a-z0-9]{6}$")
        self.assertRegex(second, r"^[a-z0-9]{6}$")
        self.assertNotEqual(first, second)
        self.request("POST", "families/join", member, {"code": first}, expected=404)
        self.request("POST", "families/join", member, {"code": second.upper()}, expected=204)
        self.request("POST", "families/join", other, {"code": second}, expected=404)

        self.request("PUT", path, member, {"name": "Forbidden"}, expected=403)
        self.request("DELETE", f"{path}/members/{owner_id}", owner, expected=403)
        self.request("DELETE", f"{path}/members/{owner_id}", member, expected=403)
        self.request("DELETE", f"{path}/members/{member_id}", owner, expected=204)
        self.assertEqual(self.request("GET", "families", member), [])

        code = self.request("POST", f"{path}/invites", owner)["code"]
        self.request("DELETE", f"{path}/invites", other, expected=403)
        self.request("DELETE", f"{path}/invites", owner, expected=204)
        self.request("POST", "families/join", other, {"code": code}, expected=404)

    def test_opening_invitation_reuses_active_code(self):
        owner, _ = self.register("Owner")
        member, _ = self.register("Member")
        outsider, _ = self.register("Outsider")
        self.request("POST", "families", owner, {"name": "Invitations"}, expected=201)
        family = self.request("GET", "families", owner)[0]
        path = f"families/{family['id']}/invites"

        self.request("PUT", path, outsider, expected=403)
        first = self.request("PUT", path, owner)
        self.assertRegex(first["code"], r"^[a-z0-9]{6}$")
        self.assertGreater(first["expires_at"], 0)
        self.assertEqual(self.request("PUT", path, owner), first)

        replacement = self.request("POST", path, owner)
        self.assertNotEqual(first["code"], replacement["code"])
        self.assertEqual(self.request("PUT", path, owner), replacement)
        self.request("POST", "families/join", member, first, expected=404)
        self.request("POST", "families/join", member, replacement, expected=204)
        self.request("PUT", path, member, expected=403)
        fresh = self.request("PUT", path, owner)
        self.assertRegex(fresh["code"], r"^[a-z0-9]{6}$")
        self.assertEqual(self.request("PUT", path, owner), fresh)

    def test_join_rate_limit(self):
        token, _ = self.register("Rate limit test")
        # This malformed code is guaranteed not to correspond to a real invitation.
        for _ in range(10):
            self.request("POST", "families/join", token, {"code": "invalid"}, expected=404)
        self.request("POST", "families/join", token, {"code": "invalid"}, expected=429)


if __name__ == "__main__":
    unittest.main()
