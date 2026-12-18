"""Live tests with local Mailpit and a disposable test database only."""

import json
import os
import re
import time
import unittest
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import urlopen
from uuid import uuid4

from profile_api import ProfileTests

MAILPIT = os.environ.get("UNWRAP_TEST_MAILPIT", "http://127.0.0.1:8025").rstrip("/")


class EmailRecoveryTests(ProfileTests):
    def mail_code(self, email, expected_text):
        query = urlencode({"query": f"to:{email}"})
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline:
            try:
                with urlopen(f"{MAILPIT}/view/latest.txt?{query}", timeout=5) as response:
                    body = response.read().decode()
                if expected_text in body:
                    match = re.search(r"\b[0-9]{8}\b", body)
                    if match:
                        return match.group(0)
            except HTTPError as error:
                if error.code != 404:
                    raise
            time.sleep(0.5)
        self.fail("No matching email arrived in the test mailbox")

    def test_verify_and_recover_password(self):
        email = f"{uuid4().hex}@example.test"
        old_password = uuid4().hex
        new_password = uuid4().hex
        registered = self.request("POST", "auth/register", data={
            "email": email,
            "display_name": "Email test",
            "password": old_password,
        }, expected=201)
        token = registered["token"]
        self.assertFalse(registered["user"]["email_verified"])

        # Recovery request must not reveal that the address is unverified.
        self.request("POST", "auth/password/request", data={"email": email}, expected=202)
        self.request("POST", "auth/password/request",
                     data={"email": f"{uuid4().hex}@example.test"}, expected=202)
        self.request("POST", "auth/email/request", token, {"language": "en"}, expected=202)
        code = self.mail_code(email, "Your verification code")
        wrong = "00000000" if code != "00000000" else "11111111"
        self.request("POST", "auth/email/confirm", token, {"code": wrong}, expected=400)
        self.request("POST", "auth/email/confirm", token, {"code": code}, expected=204)
        self.assertTrue(self.request("GET", "me", token)["email_verified"])
        self.request("POST", "auth/email/confirm", token, {"code": code}, expected=400)

        second = self.request("POST", "auth/login", data={
            "email": email, "password": old_password,
        })["token"]
        self.request("POST", "auth/password/request", data={
            "email": email, "language": "en",
        }, expected=202)
        reset_code = self.mail_code(email, "Your password reset code")

        payload = {"email": email, "code": reset_code, "password": new_password}
        wrong = "00000000" if reset_code != "00000000" else "11111111"
        self.request("POST", "auth/password/reset", data={**payload, "code": wrong}, expected=400)
        self.request("POST", "auth/password/reset", data=payload, expected=204)
        self.request("GET", "me", token, expected=401)
        self.request("GET", "me", second, expected=401)
        self.request("POST", "auth/password/reset", data=payload, expected=400)
        self.request("POST", "auth/login", data={
            "email": email, "password": old_password,
        }, expected=401)
        login = self.request("POST", "auth/login", data={
            "email": email, "password": new_password,
        })
        self.assertTrue(login["user"]["email_verified"])

    def test_five_wrong_codes_lock_challenge(self):
        token, _ = self.register("Code limit")
        email = self.request("GET", "me", token)["email"]
        self.request("POST", "auth/email/request", token, {"language": "en"}, expected=202)
        code = self.mail_code(email, "Your verification code")
        wrong = "00000000" if code != "00000000" else "11111111"
        for _ in range(5):
            self.request("POST", "auth/email/confirm", token, {"code": wrong}, expected=400)
        self.request("POST", "auth/email/confirm", token, {"code": code}, expected=400)
        self.assertFalse(self.request("GET", "me", token)["email_verified"])


if __name__ == "__main__":
    if os.environ.get("UNWRAP_TEST_LOCAL_EMAIL") != "1":
        raise SystemExit("Set UNWRAP_TEST_LOCAL_EMAIL=1 only for a disposable database and local Mailpit.")
    unittest.main()
