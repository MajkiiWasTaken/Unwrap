"""Live calendar authorization tests. Use an isolated test database."""

import unittest
from profile_api import ProfileTests


class EventTests(ProfileTests):
    def test_calendar_permissions_and_wish_lifetime(self):
        owner, owner_id = self.register("Owner")
        member, _ = self.register("Member")
        outsider, _ = self.register("Outsider")

        profile = {"display_name": "Owner", "bio": "", "birthday": "02-29"}
        self.assertEqual(self.request("PUT", "profile", owner, profile)["birthday"], "02-29")
        self.request("PUT", "profile", owner, {**profile, "birthday": "04-31"}, expected=400)
        self.request("POST", "families", owner, {"name": "Calendar"}, expected=201)

        family = self.request("GET", "families", owner)[0]
        family_id = family["id"]
        path = f"families/{family_id}/events"
        data = {"title": "Christmas", "event_date": "2027-12-24"}
        self.request("POST", path, outsider, data, expected=403)
        self.request("POST", path, owner, {**data, "event_date": "2027-02-29"}, expected=400)
        self.request("POST", path, owner, data, expected=201)
        event_id = self.request("GET", "families", owner)[0]["events"][0]["id"]

        invite = self.request("POST", f"families/{family_id}/invites", owner)
        self.request("POST", "families/join", member, invite, expected=204)
        other_view = self.request("GET", "families", member)[0]
        self.assertFalse(other_view["events"][0]["can_edit"])
        self.assertEqual(
            next(person for person in other_view["members"] if person["id"] == owner_id)["birthday"],
            "02-29",
        )
        self.assertEqual(self.request("GET", "families", outsider), [])
        self.request("PUT", f"{path}/{event_id}", member, data, expected=403)

        wish = {
            "title": "Calendar wish", "note": "", "product_url": "",
            "image_url": "", "price_minor": None, "currency": "CZK",
            "family_id": family_id, "event_id": event_id, "recipients": [],
        }
        self.request("POST", "wishes", owner, {**wish, "family_id": None}, expected=400)
        self.request("POST", "wishes", owner, wish, expected=201)
        self.request("DELETE", f"{path}/{event_id}", owner, expected=204)
        result = self.request("GET", "wishes", owner)["wishes"]
        saved = next(item for item in result if item["title"] == "Calendar wish")
        self.assertIsNone(saved["event_id"])
        self.assertEqual(saved["family_id"], family_id)


if __name__ == "__main__":
    unittest.main()
