"""Live profile authorization and dashboard smoke test; use a test database."""

import base64
import json
import os
import unittest
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from uuid import uuid4

BASE_URL = os.environ.get("UNWRAP_TEST_URL", "http://127.0.0.1:8080").rstrip("/")
JPEG = base64.b64decode("/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAAQABADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDjaKKK5jxz/9k=")

class ProfileTests(unittest.TestCase):
    def request(self, method, path, token=None, data=None, expected=200, raw=False):
        headers = {"Content-Type": "image/jpeg" if raw else "application/json"}
        if token:
            headers["Authorization"] = f"Bearer {token}"
        body = data if raw else json.dumps(data).encode() if data is not None else None
        request = Request(f"{BASE_URL}/api/v1/{path}", data=body, headers=headers, method=method)
        try:
            with urlopen(request, timeout=30) as response:
                status, result = response.status, response.read()
        except HTTPError as error:
            status, result = error.code, error.read()
        self.assertEqual(status, expected)
        if raw or path.endswith("/avatar") and method == "GET" and status == 200:
            return result
        return json.loads(result) if result else None

    def register(self, label):
        session = self.request("POST", "auth/register", data={
            "email": f"{uuid4().hex}@example.test",
            "display_name": label,
            "password": uuid4().hex,
        }, expected=201)
        return session["token"], session["user"]["id"]

    def test_profile_photo_scope_and_dashboard(self):
        owner, owner_id = self.register("Owner")
        member, _ = self.register("Member")
        outsider, _ = self.register("Outsider")
        updated = self.request("PUT", "profile", owner, {
            "display_name": "Updated", "bio": "Gift ideas",
        })
        self.assertEqual(updated["bio"], "Gift ideas")
        self.request("PUT", "profile/avatar", owner, JPEG, raw=True)
        self.assertTrue(self.request("GET", "me", owner)["avatar_version"])
        path = f"profile/{owner_id}/avatar"
        self.request("GET", path, outsider, expected=404)
        self.assertTrue(self.request("GET", path, owner).startswith(b"\xff\xd8"))
        self.request("POST", "families", owner, {"name": "Profile test"}, expected=201)
        family = self.request("GET", "families", owner)[0]
        invitation = self.request("POST", f"families/{family['id']}/invites", owner)
        self.request("POST", "families/join", member, invitation, expected=204)
        self.assertTrue(self.request("GET", path, member).startswith(b"\xff\xd8"))
        profile = next(item for item in self.request("GET", "families", member)[0]["members"]
                       if item["id"] == owner_id)
        self.assertEqual(profile["bio"], "Gift ideas")
        self.assertNotIn("email", profile)
        self.assertEqual(self.request("GET", "dashboard", owner)["family_count"], 1)
        self.request("DELETE", "profile/avatar", owner)
        self.request("GET", path, member, expected=404)

if __name__ == "__main__":
    unittest.main()
