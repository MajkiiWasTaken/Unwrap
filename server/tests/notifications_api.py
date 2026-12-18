"""Live notification tests; run against an isolated migrated test database."""
import unittest
from datetime import datetime, timezone

from profile_api import ProfileTests


class NotificationTests(ProfileTests):
    def inbox(self, token):
        return self.request("GET", "notifications", token)

    def test_scoped_notifications_and_read_state(self):
        owner, owner_id = self.register("Owner")
        recipient, recipient_id = self.register("Recipient")
        buyer, _ = self.register("Buyer")
        outsider, _ = self.register("Outsider")

        self.request("POST", "families", owner, {"name": "Notifications"}, expected=201)
        family_id = self.request("GET", "families", owner)[0]["id"]
        for token in (recipient, buyer):
            invite = self.request("POST", f"families/{family_id}/invites", owner)
            self.request("POST", "families/join", token, invite, expected=204)

        wish = {
            "title": "Shared gift", "note": "", "product_url": "",
            "image_url": "", "price_minor": None, "currency": "CZK",
            "family_id": family_id, "recipients": [recipient_id],
        }
        self.request("POST", "wishes", owner, wish, expected=201)

        invitation = self.inbox(recipient)["notifications"][0]
        self.assertEqual(invitation["kind"], "shared_invite")
        wish_id = invitation["wish_id"]
        self.assertEqual(self.inbox(buyer)["notifications"], [])
        self.assertEqual(self.inbox(outsider)["notifications"], [])
        self.request("PUT", f"notifications/{invitation['id']}/read", outsider, expected=404)
        self.request("PUT", f"notifications/{invitation['id']}/read", recipient, expected=204)
        self.assertEqual(self.inbox(recipient)["unread_count"], 0)

        self.request("POST", f"wishes/{wish_id}/decision", recipient, {"accept": True}, expected=204)
        self.assertEqual(self.inbox(recipient)["notifications"], [])
        buyer_inbox = self.inbox(buyer)
        self.assertEqual(buyer_inbox["unread_count"], 1)
        self.assertEqual(buyer_inbox["notifications"][0]["kind"], "new_wish")
        self.request("POST", f"wishes/{wish_id}/reservation", buyer, expected=201)
        self.assertEqual(self.inbox(owner)["notifications"], [])
        self.assertEqual(self.inbox(recipient)["notifications"], [])

        self.request("PUT", "notifications/settings", buyer, {
            "new_wishes": False, "shared_invites": True, "birthdays": True,
        }, expected=204)
        self.assertEqual(self.inbox(buyer)["notifications"], [])
        self.request("PUT", "notifications/settings", buyer, {
            "new_wishes": True, "shared_invites": True, "birthdays": True,
        }, expected=204)
        self.request("PUT", "notifications/read-all", buyer, expected=204)
        self.assertEqual(self.inbox(buyer)["unread_count"], 0)

        birthday = datetime.now(timezone.utc).strftime("%m-%d")
        self.request("PUT", "profile", owner, {
            "display_name": "Owner", "bio": "", "birthday": birthday,
        })
        first = self.inbox(buyer)
        second = self.inbox(buyer)
        reminders = [item for item in second["notifications"] if item["kind"] == "birthday"]
        self.assertEqual(len(reminders), 1)
        self.assertEqual(reminders[0]["actor_id"], owner_id)
        self.assertEqual(first["unread_count"], second["unread_count"])

        self.request("POST", f"families/{family_id}/leave", buyer, expected=204)
        self.assertEqual(self.inbox(buyer)["notifications"], [])


if __name__ == "__main__":
    unittest.main()
