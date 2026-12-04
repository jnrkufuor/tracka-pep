"""
Stage 6 integrated QA: whole journeys through the API, one test per journey,
the way a player, a guardian and someone holding a link would meet them.

Goal ids → modes: fun=Casual, school=Trial-ready, academy=Pathway,
standout=Push, better=Steady, looking=Explore.
"""

from __future__ import annotations

import re

import pytest
from fastapi.testclient import TestClient
from test_guardian import PHONE
from test_player_api import headers, signup, upload

from pep.api.app import app
from pep.players import guardian, sms
from pep.worker import Worker

ADULT = {"displayName": "Ama Owusu", "birthDate": "2000-03-01", "region": "Ashanti"}
PLANNED = ("school", "academy", "standout", "better")


@pytest.fixture(autouse=True)
def _no_wait(monkeypatch):
    monkeypatch.setattr(guardian, "RESEND_SECONDS", 0)


def _pep_sessions(week: dict) -> int:
    return sum(1 for d in week["days"] for i in d["items"] if i["kind"] == "pep")


def test_six_fresh_accounts_plan_only_where_the_goal_plans():
    with TestClient(app) as client:
        for goal in ("fun", "school", "academy", "standout", "better", "looking"):
            h = signup(client, f"{goal}@example.com")
            me = client.patch("/v1/me", json={**ADULT, "goal": goal}, headers=headers(h)).json()
            assert me["profile"]["goal"] == goal
            week = client.get("/v1/week", headers=headers(h)).json()
            if goal in PLANNED:
                assert week["sessionsPerWeek"] > 0, goal
            else:
                assert week["sessionsPerWeek"] == 0 and _pep_sessions(week) == 0, goal
            # Nothing measured yet: nothing invented.
            assert client.get("/v1/videos", headers=headers(h)).json() == []
            assert not client.get("/v1/card", headers=headers(h)).json()["link"]["on"]


def test_switching_goals_keeps_videos_card_link_and_layouts(blank_video, fake_perceiver):
    with TestClient(app) as client:
        h = signup(client)
        client.patch("/v1/me", json={**ADULT, "goal": "academy", "positions": ["ST"]}, headers=headers(h))
        vid = upload(client, h, blank_video, "Sunday match")
        Worker(perceiver=fake_perceiver).run(drain=True)
        client.patch("/v1/card", json={"portfolio": [vid]}, headers=headers(h))
        link = client.put("/v1/card/link", json={"on": True}, headers=headers(h)).json()["link"]["url"]
        token = link.rsplit("/c/", 1)[1]
        layout = {"order": ["session"], "hidden": ["community"]}
        client.patch("/v1/me", json={"settings": {"homeLayouts": {"academy": layout}}}, headers=headers(h))

        for goal in ("looking", "fun", "academy"):
            me = client.patch("/v1/me", json={"goal": goal}, headers=headers(h)).json()
            assert me["profile"]["goal"] == goal
            assert [v["id"] for v in client.get("/v1/videos", headers=headers(h)).json()] == [vid]
            assert client.get(f"/v1/c/{token}").status_code == 200, goal  # the shared link survives
            assert me["settings"]["homeLayouts"]["academy"] == layout
        assert client.get(f"/v1/c/{token}").json()["clips"][0]["id"] == vid


def test_one_off_video_feedback_is_private_and_starts_no_plan(blank_video, fake_perceiver):
    with TestClient(app) as client:
        h = signup(client)
        client.patch("/v1/me", json={**ADULT, "goal": "looking"}, headers=headers(h))
        vid = upload(client, h, blank_video, "Kickabout")
        Worker(perceiver=fake_perceiver).run(drain=True)
        other = signup(client, "other@example.com")
        client.patch("/v1/me", json=ADULT, headers=headers(other))
        assert client.get(f"/v1/videos/{vid}", headers=headers(other)).status_code == 404
        assert client.get("/v1/week", headers=headers(h)).json()["sessionsPerWeek"] == 0


def test_guardian_journey_approve_share_decline_withdraw_and_old_links(blank_video, fake_perceiver):
    with TestClient(app) as client:
        h = signup(client, "kid@example.com")
        client.patch(
            "/v1/me",
            json={**ADULT, "birthDate": "2011-05-05", "goal": "academy", "positions": ["ST"]},
            headers=headers(h),
        )
        assert client.get("/v1/me", headers=headers(h)).json()["needsGuardian"]
        r = client.put("/v1/guardian", json={"phone": PHONE, "relation": "parent"}, headers=headers(h))
        assert r.status_code == 200, r.text
        code = re.search(r"/g/([A-Z0-9]{4})", sms.last_text_to(PHONE)).group(1)
        # The page before the code shows a first name and a masked number only.
        assert set(client.get(f"/v1/g/{code}").json()) == {"childFirstName", "needsCode", "phone"}
        client.post(f"/v1/g/{code}/code")
        otp = re.search(r"code is (\d{4})", sms.last_text_to(PHONE)).group(1)
        g = {"X-Guardian-Session": client.post(f"/v1/g/{code}/verify", json={"code": otp}).json()["session"]}
        client.post(f"/v1/g/{code}/decide", json={"kind": "account", "yes": True, "agree": True}, headers=g)
        me = client.get("/v1/me", headers=headers(h)).json()
        assert not me["needsGuardian"] and not me["permissions"]["shareCard"]

        # The player asks to share the card; the guardian declines, then says yes.
        client.post("/v1/guardian/requests", json={"kind": "shareCard"}, headers=headers(h))
        client.post(f"/v1/g/{code}/decide", json={"kind": "shareCard", "yes": False}, headers=g)
        assert client.put("/v1/card/link", json={"on": True}, headers=headers(h)).status_code == 403
        client.patch(f"/v1/g/{code}/permissions", json={"shareCard": True}, headers=g)
        vid = upload(client, h, blank_video, "Sunday match")
        Worker(perceiver=fake_perceiver).run(drain=True)
        client.patch("/v1/card", json={"portfolio": [vid]}, headers=headers(h))
        token = (
            client.put("/v1/card/link", json={"on": True}, headers=headers(h))
            .json()["link"]["url"]
            .rsplit("/c/", 1)[1]
        )
        card = client.get(f"/v1/c/{token}").json()
        assert card["photoUrl"] is None and "Ama Owusu" not in str(card)

        # Sharing off: the old link and its media go neutral, the account stays.
        client.post(f"/v1/g/{code}/sharing-off", headers=g)
        assert client.get(f"/v1/c/{token}").status_code == 404
        assert client.get(f"/v1/c/{token}/media/{vid}/video", follow_redirects=False).status_code == 404
        assert "unavailable" in client.get(f"/c/{token}").text
        assert not client.get("/v1/me", headers=headers(h)).json()["needsGuardian"]
        # A later yes doesn't quietly reopen the old link.
        client.patch(f"/v1/g/{code}/permissions", json={"shareCard": True}, headers=g)
        assert client.get(f"/v1/c/{token}").status_code == 404

        # Withdrawing account consent: back to private mode, nothing deleted.
        client.post(f"/v1/g/{code}/revoke", headers=g)
        assert client.get("/v1/me", headers=headers(h)).json()["needsGuardian"]
        assert [v["id"] for v in client.get("/v1/videos", headers=headers(h)).json()] == [vid]
        assert guardian.status(client.get("/v1/me", headers=headers(h)).json()["id"]) == "revoked"
