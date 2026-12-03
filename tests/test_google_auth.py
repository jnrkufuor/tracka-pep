"""Sign in with Google: a real RS256 token signed by a test key, checked like Google's."""

import time

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient

from pep.api.app import app
from pep.config import settings
from pep.players import google_auth

KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)


class FakeKeys:
    def get_signing_key_from_jwt(self, token):
        class K:
            key = KEY.public_key()

        return K()


def token(**over) -> str:
    claims = {
        "iss": "https://accounts.google.com",
        "aud": "web-client",
        "email": "ama@gmail.com",
        "email_verified": True,
        "exp": int(time.time()) + 600,
        "iat": int(time.time()),
    } | over
    return jwt.encode(claims, KEY, algorithm="RS256")


@pytest.fixture
def google(monkeypatch):
    monkeypatch.setattr(google_auth, "_keys", lambda: FakeKeys())
    monkeypatch.setattr(settings(), "google_client_ids", ["web-client"])


def test_google_sign_in_makes_one_account_then_logs_in(google):
    with TestClient(app) as c:
        a = c.post("/v1/auth/google", json={"idToken": token()})
        assert a.status_code == 200, a.text
        b = c.post("/v1/auth/google", json={"idToken": token()})
        me_a = c.get("/v1/me", headers={"Authorization": f"Bearer {a.json()['accessToken']}"}).json()
        me_b = c.get("/v1/me", headers={"Authorization": f"Bearer {b.json()['accessToken']}"}).json()
        assert me_a["id"] == me_b["id"]


def test_google_tokens_for_another_app_or_unverified_are_refused(google):
    with TestClient(app) as c:
        assert c.post("/v1/auth/google", json={"idToken": token(aud="someone-else")}).status_code == 401
        assert c.post("/v1/auth/google", json={"idToken": token(email_verified=False)}).status_code == 401
        assert c.post("/v1/auth/google", json={"idToken": token(iss="evil.example")}).status_code == 401
