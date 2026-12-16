"""
Stage 7, launch scope: three launch goals plus Explore, offered from one list.

What these check: the new goals are real goals (saved, planned, scored);
the offered list is a setting, not code; every older goal keeps working for
the accounts that have it, offered or not; skipping a question stores nothing.
"""

from __future__ import annotations

from fastapi.testclient import TestClient
from test_player_api import headers, signup

from pep.api.app import app
from pep.config import settings
from pep.players.store import plan_sessions

ADULT = {"displayName": "Ama Owusu", "birthDate": "2000-03-01"}


def _player(client, email: str, **profile) -> dict:
    h = signup(client, email)
    r = client.patch("/v1/me", json={**ADULT, **profile}, headers=headers(h))
    assert r.status_code == 200, r.text
    return h


def test_meta_offers_the_launch_goals_by_default():
    with TestClient(app) as client:
        assert client.get("/v1/meta").json()["offeredGoals"] == ["discover", "improve", "play", "looking"]


def test_the_offered_list_is_a_setting_and_drops_unknown_ids(monkeypatch):
    monkeypatch.setenv("PEP_OFFERED_GOALS", '["discover","academy","nonsense","looking"]')
    settings.cache_clear()
    try:
        with TestClient(app) as client:
            assert client.get("/v1/meta").json()["offeredGoals"] == ["discover", "academy", "looking"]
    finally:
        monkeypatch.delenv("PEP_OFFERED_GOALS")
        settings.cache_clear()


def test_every_goal_saves_offered_or_not():
    with TestClient(app) as client:
        h = _player(client, "all@example.com")
        for g in ("fun", "school", "academy", "standout", "better", "looking", "discover", "improve", "play"):
            r = client.patch("/v1/me", json={"goal": g}, headers=headers(h))
            assert r.status_code == 200 and r.json()["profile"]["goal"] == g, g
        assert client.patch("/v1/me", json={"goal": "scout"}, headers=headers(h)).status_code == 422


def test_plan_rules_for_the_launch_goals():
    # Improve plans by default; 0 sessions turns it off.
    assert plan_sessions({"sessionsPerWeek": 3}, "improve") == 3
    assert plan_sessions({"sessionsPerWeek": 0}, "improve") == 0
    # Get discovered and Find my game: only when the player asks.
    for g in ("discover", "play"):
        assert plan_sessions({"sessionsPerWeek": 3}, g) == 0, g
        assert plan_sessions({"sessionsPerWeek": 2, "planOptIn": True}, g) == 2, g


def test_improve_turns_the_plan_off_and_back_on():
    with TestClient(app) as client:
        h = _player(client, "imp@example.com", goal="improve")
        assert client.get("/v1/week", headers=headers(h)).json()["sessionsPerWeek"] == 3
        client.patch("/v1/me", json={"settings": {"sessionsPerWeek": 0}}, headers=headers(h))
        assert client.get("/v1/week", headers=headers(h)).json()["sessionsPerWeek"] == 0
        client.patch("/v1/me", json={"settings": {"sessionsPerWeek": 2}}, headers=headers(h))
        assert client.get("/v1/week", headers=headers(h)).json()["sessionsPerWeek"] == 2


def test_discover_gets_no_plan_until_asked():
    with TestClient(app) as client:
        h = _player(client, "disc@example.com", goal="discover")
        assert client.get("/v1/week", headers=headers(h)).json()["sessionsPerWeek"] == 0
        r = client.patch("/v1/me", json={"settings": {"sessionsPerWeek": 2}}, headers=headers(h))
        assert r.json()["settings"]["planOptIn"] is True
        assert client.get("/v1/week", headers=headers(h)).json()["sessionsPerWeek"] == 2


def test_how_you_play_is_stored_only_when_answered():
    with TestClient(app) as client:
        h = _player(client, "style@example.com", goal="improve")
        s = client.get("/v1/me", headers=headers(h)).json()["settings"]
        assert "playsWith" not in s  # skipped: nothing invented
        s = client.patch("/v1/me", json={"settings": {"playsWith": "team"}}, headers=headers(h)).json()[
            "settings"
        ]
        assert s["playsWith"] == "team"
        bad = client.patch("/v1/me", json={"settings": {"playsWith": "academy"}}, headers=headers(h))
        assert bad.status_code == 422


def test_skipping_position_and_foot_stores_none():
    with TestClient(app) as client:
        h = _player(client, "skip@example.com", goal="discover")
        p = client.get("/v1/me", headers=headers(h)).json()["profile"]
        assert p["positions"] == [] and p["foot"] is None


def test_layouts_for_new_goals_keep_the_old_ones():
    with TestClient(app) as client:
        h = _player(client, "lay@example.com", goal="academy")
        lay = {"order": [], "hidden": ["challenge"]}
        client.patch("/v1/me", json={"settings": {"homeLayouts": {"academy": lay}}}, headers=headers(h))
        r = client.patch(
            "/v1/me",
            json={"goal": "discover", "settings": {"homeLayouts": {"discover": lay}}},
            headers=headers(h),
        )
        assert set(r.json()["settings"]["homeLayouts"]) == {"academy", "discover"}


def test_discover_and_improve_can_send_pep_a_video_without_a_position(blank_video):
    with TestClient(app) as client:
        for g in ("discover", "improve", "play"):
            h = _player(client, f"vid-{g}@example.com", goal=g)
            with blank_video.open("rb") as f:
                r = client.post("/v1/videos", files={"video": ("c.mp4", f, "video/mp4")}, headers=headers(h))
            assert r.status_code == 202, (g, r.text)
