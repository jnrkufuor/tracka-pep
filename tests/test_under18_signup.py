"""
Under-18 sign-up (UX spec v1.1, decision D1).

Guardian texts aren't live yet, so nobody under 18 should be able to open an
account in public. The setting `under18_signup` decides:

    paused    nobody under 18 can finish setting up (the default)
    testing   only listed accounts can, and for them the "already said yes"
              tick counts while texts are off
    open      anyone can, but only a real guardian yes opens the account
"""

from __future__ import annotations

from fastapi.testclient import TestClient
from test_player_api import headers, signup

from pep.api.app import app
from pep.config import settings

CHILD = {"displayName": "Kofi Mensah", "birthDate": "2013-03-01", "sex": "male", "guardianConsent": True}
ADULT = {"displayName": "Ama Owusu", "birthDate": "2000-03-01", "sex": "female"}


def test_paused_blocks_under_18_but_not_adults(monkeypatch):
    monkeypatch.setattr(settings(), "under18_signup", "paused")
    with TestClient(app) as client:
        h = signup(client, "kid@example.com")
        r = client.patch("/v1/me", json=CHILD, headers=headers(h))
        assert r.status_code == 403 and "under 18" in r.json()["detail"]
        me = client.get("/v1/me", headers=headers(h)).json()
        assert me["profile"]["birthDate"] is None and me["under18Signup"] is False

        a = signup(client, "adult@example.com")
        assert client.patch("/v1/me", json=ADULT, headers=headers(a)).status_code == 200


def test_testing_lets_only_listed_accounts_in_and_only_they_can_self_confirm(monkeypatch):
    monkeypatch.setattr(settings(), "under18_signup", "testing")
    monkeypatch.setattr(settings(), "under18_testers", ["Tester@Example.com"])
    with TestClient(app) as client:
        t = signup(client, "tester@example.com")
        r = client.patch("/v1/me", json=CHILD, headers=headers(t))
        assert r.status_code == 200, r.text
        me = r.json()
        assert me["under18Signup"] and me["selfConfirm"] and not me["needsGuardian"]

        o = signup(client, "other@example.com")
        assert client.patch("/v1/me", json=CHILD, headers=headers(o)).status_code == 403


def test_open_needs_a_real_guardian_yes(monkeypatch):
    monkeypatch.setattr(settings(), "under18_signup", "open")
    with TestClient(app) as client:
        h = signup(client, "kid2@example.com")
        me = client.patch("/v1/me", json=CHILD, headers=headers(h)).json()
        # Allowed in, but the tick no longer opens the account: the guardian must say yes.
        assert me["under18Signup"] and not me["selfConfirm"] and me["needsGuardian"]


def test_an_existing_under_18_account_keeps_its_data_when_paused(monkeypatch):
    with TestClient(app) as client:
        h = signup(client, "kid3@example.com")  # set up while testing was on
        assert client.patch("/v1/me", json=CHILD, headers=headers(h)).status_code == 200
        monkeypatch.setattr(settings(), "under18_signup", "paused")
        me = client.get("/v1/me", headers=headers(h)).json()
        assert me["profile"]["displayName"] == "Kofi Mensah"  # nothing deleted
        assert me["needsGuardian"]  # but the tick no longer counts
        # Other profile changes still work; only setting an under-18 birth date is blocked.
        assert client.patch("/v1/me", json={"town": "Kumasi"}, headers=headers(h)).status_code == 200
