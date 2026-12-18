"""Live session tests for a disposable database.

Start the API with UNWRAP_WEB_ORIGIN=https://app.example.test.
The test supplies Origin and Cookie headers manually; actual HTTPS and
browser behavior must still be checked in a deployed integration test.
"""

import json
import os
import unittest
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from uuid import uuid4

BASE = os.environ.get("UNWRAP_TEST_URL", "http://127.0.0.1:8080").rstrip("/")
ORIGIN = os.environ.get("UNWRAP_TEST_WEB_ORIGIN", "https://app.example.test")


class WebSessionTests(unittest.TestCase):
    def request(self, method, path, *, data=None, headers=None, expected=200):
        request = Request(
            f"{BASE}/api/v1/{path}",
            data=json.dumps(data).encode() if data is not None else None,
            headers={"Content-Type": "application/json", **(headers or {})},
            method=method,
        )
        try:
            with urlopen(request, timeout=30) as response:
                status, result, response_headers = response.status, response.read(), response.headers
        except HTTPError as error:
            status, result, response_headers = error.code, error.read(), error.headers
        self.assertEqual(status, expected)
        return json.loads(result) if result else None, response_headers

    def test_browser_cookie_and_native_token_are_separate(self):
        email = f"{uuid4().hex}@example.test"
        data = {"email": email, "display_name": "Web test", "password": uuid4().hex}
        browser = {"X-Unwrap-Web": "1", "Origin": ORIGIN}
        self.request("POST", "auth/register", data=data,
                     headers={**browser, "Origin": "https://other.example.test"}, expected=403)
        session, response = self.request("POST", "auth/register", data=data,
                                         headers=browser, expected=201)
        marker = session["token"]
        self.assertRegex(marker, r"^web\.[0-9a-f]{64}$")
        setting = response["Set-Cookie"]
        self.assertIn("HttpOnly", setting)
        self.assertIn("Secure", setting)
        self.assertIn("SameSite=Strict", setting)
        cookie = setting.split(";", 1)[0]
        self.assertTrue(cookie.startswith("__Host-unwrap_session="))
        access = {"Cookie": cookie, "Authorization": f"Bearer {marker}"}
        self.request("GET", "me", headers={"Cookie": cookie}, expected=401)
        self.request("GET", "me", headers={"Authorization": f"Bearer {marker}"}, expected=401)
        self.request("GET", "me", headers=access)
        self.request("POST", "auth/web-session", headers={"Cookie": cookie}, expected=401)
        restored, _ = self.request("POST", "auth/web-session",
                                   headers={**browser, "Cookie": cookie})
        self.assertEqual(restored["token"], marker)

        # A later browser login rotates the credential; the old tab's marker
        # must not authorize requests with the new account's cookie.
        second, second_headers = self.request("POST", "auth/login", data=data, headers=browser)
        new_cookie = second_headers["Set-Cookie"].split(";", 1)[0]
        self.assertNotEqual(second["token"], marker)
        self.request("GET", "me", headers={**access, "Cookie": new_cookie}, expected=401)
        native, native_headers = self.request("POST", "auth/login", data=data)
        self.assertRegex(native["token"], r"^[0-9a-f]{64}$")
        self.assertIsNone(native_headers.get("Set-Cookie"))
        self.request("GET", "me", headers={"Authorization": f"Bearer {native['token']}"})
        _, logout = self.request("POST", "auth/logout", headers=access, expected=204)
        self.assertIn("Max-Age=0", logout["Set-Cookie"])
        self.request("GET", "me", headers=access, expected=401)


if __name__ == "__main__":
    if os.environ.get("UNWRAP_TEST_WEB") != "1":
        raise SystemExit("Set UNWRAP_TEST_WEB=1 only for a disposable test database.")
    unittest.main()
