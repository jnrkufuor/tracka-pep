"""
No unsolicited training (UX spec v1.1 §5, §11; Stage 2 refinement 4).

Casual players get a plan only when they ask for one; Explorers never get
one; every other goal plans by default. The stored `sessionsPerWeek` is
left alone, so switching back to a planning goal keeps the player's number.
"""

from __future__ import annotations

from fastapi.testclient import TestClient
from test_player_api import headers, signup

from pep.api.app import app
from pep.players.store import plan_sessions

ADULT = {"displayName": "Ama Owusu", "birthDate": "2000-03-01"}


def test_the_rule():
    assert plan_sessions({"sessionsPerWeek": 3}, "fun") == 0
    assert plan_sessions({"sessionsPerWeek": 1, "planOptIn": True}, "fun") == 1
    assert plan_sessions({"sessionsPerWeek": 3, "planOptIn": True}, "looking") == 0
    for g in ("school", "academy", "standout", "better", None):
        assert plan_sessions({"sessionsPerWeek": 3}, g) == 3


def _pep_sessions(week: dict) -> int:
    return sum(1 for d in week["days"] for i in d["items"] if i["kind"] == "pep")


def test_new_casual_and_explorer_accounts_get_no_sessions_or_reminders():
    with TestClient(app) as client:
        for goal in ("fun", "looking"):
            h = signup(client, f"{goal}@example.com")
            assert client.patch("/v1/me", json={**ADULT, "goal": goal}, headers=headers(h)).status_code == 200
            week = client.get("/v1/week", headers=headers(h)).json()
            assert week["sessionsPerWeek"] == 0 and _pep_sessions(week) == 0, goal


def test_casual_opt_in_and_switching_goals_keeps_the_number():
    with TestClient(app) as client:
        h = signup(client, "casual@example.com")
        client.patch("/v1/me", json={**ADULT, "goal": "fun"}, headers=headers(h))
        # Asking for help staying fit (onboarding) or picking sessions in Pep.
        r = client.patch("/v1/me", json={"settings": {"sessionsPerWeek": 1}}, headers=headers(h))
        assert r.json()["settings"]["planOptIn"] is True
        assert client.get("/v1/week", headers=headers(h)).json()["sessionsPerWeek"] == 1
        # Turning it off again.
        client.patch("/v1/me", json={"settings": {"planOptIn": False}}, headers=headers(h))
        assert client.get("/v1/week", headers=headers(h)).json()["sessionsPerWeek"] == 0
        # A planning goal plans with the stored number.
        client.patch("/v1/me", json={"goal": "school"}, headers=headers(h))
        assert client.get("/v1/week", headers=headers(h)).json()["sessionsPerWeek"] == 1
