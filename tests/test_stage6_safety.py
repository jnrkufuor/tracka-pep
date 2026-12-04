"""
Stage 6 safety checks (UX spec v1.1 §12): who may consent, sharing versus
account consent, the guardian page's session and code limits, isolation,
and games for under-18s.
"""

from __future__ import annotations

import re
from datetime import timedelta

import pytest
from fastapi.testclient import TestClient
from test_guardian import PHONE
from test_player_api import complete_profile, headers, signup

from pep.api.app import app
from pep.players import guardian, sms


@pytest.fixture(autouse=True)
def _no_wait(monkeypatch):
    monkeypatch.setattr(guardian, "RESEND_SECONDS", 0)


def _link(client, h, relation: str | None = "parent", phone: str = PHONE) -> str:
    body = {"phone": phone} | ({"relation": relation} if relation else {})
    assert client.put("/v1/guardian", json=body, headers=headers(h)).status_code == 200
    return re.search(r"/g/([A-Z0-9]{4})", sms.last_text_to(phone)).group(1)


def _session(client, link: str, phone: str = PHONE) -> dict:
    assert client.post(f"/v1/g/{link}/code").status_code == 202
    otp = re.search(r"code is (\d{4})", sms.last_text_to(phone)).group(1)
    return {"X-Guardian-Session": client.post(f"/v1/g/{link}/verify", json={"code": otp}).json()["session"]}


def _minor(client, email: str = "kid@example.com") -> dict:
    h = signup(client, email)
    complete_profile(client, h, birth="2011-05-05")
    return h


def test_a_coach_cannot_give_account_consent():
    with TestClient(app) as client:
        h = _minor(client)
        link = _link(client, h, relation="coach")
        g = _session(client, link)
        r = client.post(
            f"/v1/g/{link}/decide", json={"kind": "account", "yes": True, "agree": True}, headers=g
        )
        assert r.status_code == 422 and "parent or legal guardian" in r.json()["detail"]
        assert client.get("/v1/me", headers=headers(h)).json()["needsGuardian"]
        # The same person confirming they ARE the parent or guardian can.
        r = client.post(
            f"/v1/g/{link}/decide",
            json={"kind": "account", "yes": True, "agree": True, "relation": "guardian"},
            headers=g,
        )
        assert r.status_code == 200 and not client.get("/v1/me", headers=headers(h)).json()["needsGuardian"]


def test_a_text_yes_with_unknown_or_coach_relation_does_not_open_the_account(monkeypatch):
    from pep.config import settings

    monkeypatch.setattr(settings(), "sms_webhook_secret", "hook")
    with TestClient(app) as client:
        for relation, email in ((None, "u1@example.com"), ("coach", "u2@example.com")):
            h = _minor(client, email)
            link = _link(client, h, relation=relation)
            r = client.post(
                "/v1/sms/inbound",
                json={"from": "+233241234567", "text": f"YES {link}"},
                headers={"X-SMS-Secret": "hook"},
            )
            assert r.status_code == 200 and r.json() == {"ok": False}
            assert client.get("/v1/me", headers=headers(h)).json()["needsGuardian"]
            assert "parent or legal guardian" in sms.last_text_to(PHONE)


def test_old_coach_approvals_need_a_parent_or_guardian():
    with TestClient(app) as client:
        h = _minor(client)
        link = _link(client, h, relation="parent")
        g = _session(client, link)
        client.post(f"/v1/g/{link}/decide", json={"kind": "account", "yes": True, "agree": True}, headers=g)
        uid = client.get("/v1/me", headers=headers(h)).json()["id"]
        from sqlalchemy import update

        from pep import db

        with db.engine().begin() as c:  # an approval stored before Stage 6 by a "coach"
            c.execute(
                update(guardian.guardians).where(guardian.guardians.c.user_id == uid).values(relation="coach")
            )
        assert guardian.status(uid) == "pending"
        assert client.get("/v1/me", headers=headers(h)).json()["needsGuardian"]


def test_turning_off_sharing_keeps_the_account_withdrawing_consent_does_not():
    with TestClient(app) as client:
        h = _minor(client)
        link = _link(client, h)
        g = _session(client, link)
        client.post(f"/v1/g/{link}/decide", json={"kind": "account", "yes": True, "agree": True}, headers=g)
        client.patch(
            f"/v1/g/{link}/permissions",
            json={"post": True, "shareCard": True, "search": True, "games": True},
            headers=g,
        )
        page = client.post(f"/v1/g/{link}/sharing-off", headers=g).json()
        assert page["status"] == "approved"  # the account stays
        assert not any(page["permissions"][k] for k in ("post", "shareCard", "search", "games"))
        assert set(page["statuses"].values()) == {"revoked"}
        me = client.get("/v1/me", headers=headers(h)).json()
        assert not me["needsGuardian"] and me["permissions"]["account"]
        page = client.post(f"/v1/g/{link}/revoke", headers=g).json()
        assert page["status"] == "revoked"
        assert client.get("/v1/me", headers=headers(h)).json()["needsGuardian"]


def test_guardian_sessions_expire_after_a_day(monkeypatch):
    with TestClient(app) as client:
        h = _minor(client)
        link = _link(client, h)
        g = _session(client, link)
        assert not client.get(f"/v1/g/{link}", headers=g).json().get("needsCode")
        later = guardian.now() + timedelta(days=1, minutes=1)
        monkeypatch.setattr(guardian, "now", lambda: later)
        assert client.get(f"/v1/g/{link}", headers=g).json().get("needsCode")
        assert client.post(f"/v1/g/{link}/revoke", headers=g).status_code == 401


def test_codes_run_out_after_five_wrong_tries_and_ten_minutes(monkeypatch):
    with TestClient(app) as client:
        h = _minor(client)
        link = _link(client, h)
        assert client.post(f"/v1/g/{link}/code").status_code == 202
        right = re.search(r"code is (\d{4})", sms.last_text_to(PHONE)).group(1)
        wrong = "0000" if right != "0000" else "1111"
        for _ in range(guardian.CODE_TRIES):
            assert client.post(f"/v1/g/{link}/verify", json={"code": wrong}).status_code == 401
        assert client.post(f"/v1/g/{link}/verify", json={"code": right}).status_code == 401  # locked
        assert client.post(f"/v1/g/{link}/code").status_code == 202
        right = re.search(r"code is (\d{4})", sms.last_text_to(PHONE)).group(1)
        later = guardian.now() + timedelta(minutes=guardian.CODE_MINUTES + 1)
        monkeypatch.setattr(guardian, "now", lambda: later)
        assert client.post(f"/v1/g/{link}/verify", json={"code": right}).status_code == 401  # too old


def test_at_most_five_codes_a_day():
    with TestClient(app) as client:
        h = _minor(client)
        link = _link(client, h)
        for _ in range(guardian.CODES_PER_DAY):
            assert client.post(f"/v1/g/{link}/code").status_code == 202
        assert client.post(f"/v1/g/{link}/code").status_code == 429


def test_unauthorised_guardian_requests_are_refused():
    with TestClient(app) as client:
        h = _minor(client)
        link = _link(client, h)
        for path, method in (
            ("/decide", "post"),
            ("/permissions", "patch"),
            ("/revoke", "post"),
            ("/sharing-off", "post"),
        ):
            body = {"kind": "account", "yes": True} if path == "/decide" else {}
            r = getattr(client, method)(
                f"/v1/g/{link}{path}", json=body, headers={"X-Guardian-Session": "made-up"}
            )
            assert r.status_code == 401, path
        first = client.get(f"/v1/g/{link}").json()
        assert set(first) == {"childFirstName", "needsCode", "phone"}  # nothing else before the code
        assert client.get("/v1/g/ZZZZ").status_code == 404
        # A player's own login is not a guardian session.
        assert client.post(f"/v1/g/{link}/revoke", headers=headers(h)).status_code == 401


def test_under_18s_can_join_games_with_a_yes_but_not_host():
    with TestClient(app) as client:
        h = _minor(client)
        link = _link(client, h)
        g = _session(client, link)
        client.post(f"/v1/g/{link}/decide", json={"kind": "account", "yes": True, "agree": True}, headers=g)
        state = client.get("/v1/games", headers=headers(h)).json()
        assert not state["canJoin"] and not state["canHost"]
        client.patch(f"/v1/g/{link}/permissions", json={"games": True}, headers=g)
        state = client.get("/v1/games", headers=headers(h)).json()
        assert state["canJoin"] and not state["canHost"]
        r = client.post(
            "/v1/games",
            json={
                "pitchId": "x",
                "title": "Kickabout",
                "kind": "casual",
                "startsAt": "2030-01-01T10:00:00Z",
                "players": 10,
            },
            headers=headers(h),
        )
        assert r.status_code == 403 and "under 18" in r.json()["detail"]
        adult = signup(client, "adult@example.com")
        complete_profile(client, adult)
        assert client.get("/v1/games", headers=headers(adult)).json()["canHost"]


def test_an_unanswered_request_expires_after_seven_days(monkeypatch):
    with TestClient(app) as client:
        h = _minor(client)
        link = _link(client, h)
        g = _session(client, link)
        client.post(f"/v1/g/{link}/decide", json={"kind": "account", "yes": True, "agree": True}, headers=g)
        client.post("/v1/guardian/requests", json={"kind": "post"}, headers=headers(h))
        later = guardian.now() + timedelta(days=guardian.ANSWER_DAYS, minutes=1)
        monkeypatch.setattr(guardian, "now", lambda: later)
        assert client.get("/v1/guardian", headers=headers(h)).json()["statuses"]["post"] == "expired"
        assert not client.get("/v1/me", headers=headers(h)).json()["permissions"]["post"]
