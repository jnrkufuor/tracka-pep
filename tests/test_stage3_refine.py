"""
Stage 3 refinements (UX spec v1.1 §5, §7): a focus from onboarding alone,
tests tied to that focus, measurements kept apart by condition, team days kept
clear, pain pausing every training suggestion, and an Explorer's one-off
video staying private without starting a plan.
"""

from __future__ import annotations

from datetime import UTC, date, datetime, timedelta

import pytest
from fastapi.testclient import TestClient
from test_player_api import headers, signup, upload

from pep.api.app import app
from pep.players import notifications, pitchside, progress, training, training_routes
from pep.worker import Worker

MON = date(2026, 11, 23)  # a Monday
ADULT = {"displayName": "Ama Owusu", "birthDate": "2000-03-01"}


@pytest.fixture(autouse=True)
def fixed_today(monkeypatch):
    monkeypatch.setattr(training_routes, "_today", lambda: MON)


def _player(client, email: str, **profile) -> dict:
    h = signup(client, email)
    r = client.patch("/v1/me", json={**ADULT, **profile}, headers=headers(h))
    assert r.status_code == 200, r.text
    return h


def test_a_focus_from_onboarding_alone_with_a_reason():
    with TestClient(app) as client:
        for pos, key in ((["ST"], "short_speed"), (["CM"], "scanning"), (None, None)):
            h = _player(
                client,
                f"f{pos}@example.com".replace("[", "").replace("]", "").replace("'", ""),
                goal="school",
                **({"positions": pos} if pos else {}),
            )
            f = client.get("/v1/focus", headers=headers(h)).json()
            assert len(f["focus"]) == 2  # no video or test needed
            assert all(x["reason"] in ("position", "starter") for x in f["focus"])
            if key:
                assert key in [x["id"] for x in f["focus"]]
                assert all(x["reason"] == "position" for x in f["focus"])


def test_the_recommended_test_measures_the_focus_and_says_why():
    with TestClient(app) as client:
        h = _player(client, "st@example.com", goal="school", positions=["ST"])
        f = client.get("/v1/focus", headers=headers(h)).json()
        # A striker's focus includes short speed: the sprint test measures it.
        assert f["nextTest"]["drill"] == "sprint_30m"
        assert "working on" in f["nextTest"]["purpose"]
        wk = client.get("/v1/week", headers=headers(h)).json()
        tests = [i["drill"] for d in wk["days"] for i in d["items"] if i["kind"] == "test"]
        assert tests == ["sprint_30m"]  # the week and Pep agree
    # No related test: it's a baseline, and the purpose says so.
    assert "starting point" in training.test_purpose("juggling", [{"id": "scanning", "name": "Scanning"}])


def test_tests_and_match_videos_are_separate_series():
    def v(day: int, kind: str, value: float) -> dict:
        return {
            "id": f"v{day}",
            "status": "READY",
            "clip_type": kind,
            "created_at": datetime(2026, 11, day, tzinfo=UTC),
            "result": {"metrics": {"sprint_30m_s": value}},
        }

    videos = [
        v(20, "match", 7.4),
        v(15, "drill", 6.9),
        v(10, "match", 6.1),
        v(5, "drill", 6.5),
    ]  # newest first
    series = [n for n in progress.numbers(videos) if n["metric"] == "sprint_30m_s"]
    assert {n["conditions"] for n in series} == {"test:drill", "video:match"}
    test = next(n for n in series if n["conditions"].startswith("test:"))
    video = next(n for n in series if n["conditions"] == "video:match")
    # Each trend is within its own conditions: never test → match.
    assert [r["value"] for r in test["results"]] == [6.5, 6.9] and test["first"] == 6.5
    assert [r["value"] for r in video["results"]] == [6.1, 7.4] and video["first"] == 6.1
    assert test["conditionsNote"] and video["conditionsNote"]


def test_push_team_days_get_no_pep_session_through_the_api():
    with TestClient(app) as client:
        h = _player(client, "push@example.com", goal="standout")
        client.post("/v1/events", json={"kind": "team", "weekdays": [1, 3]}, headers=headers(h))
        client.post("/v1/events", json={"kind": "match", "weekdays": [5]}, headers=headers(h))
        wk = client.get("/v1/week", headers=headers(h)).json()
        for d in wk["days"]:
            kinds = {i["kind"] for i in d["items"]}
            if kinds & {"team", "match"}:
                assert "pep" not in kinds, d["weekday"]


def test_pain_pauses_sessions_tests_and_reminders(monkeypatch):
    with TestClient(app) as client:
        h = _player(client, "hurt@example.com", goal="school", positions=["CM"])
        assert client.put("/v1/health", json={"status": "pain"}, headers=headers(h)).status_code == 200
        wk = client.get("/v1/week", headers=headers(h)).json()
        items = [i for d in wk["days"] for i in d["items"]]
        assert not [i for i in items if i["kind"] == "pep"]  # every session from today is rest
        assert not [i for i in items if i["kind"] == "test"]
        assert client.get("/v1/focus", headers=headers(h)).json()["nextTest"] is None
        uid = client.get("/v1/me", headers=headers(h)).json()["id"]
        sent: list[str] = []
        monkeypatch.setattr(notifications, "notify", lambda *a, **k: sent.append(str(a) + str(k)))
        notifications.sweep(uid, MON)
        assert not [x for x in sent if "reminders" in x]  # no "Pep session today"


def test_explorer_one_off_feedback_stays_private_and_starts_no_plan(blank_video, fake_perceiver):
    with TestClient(app) as client:
        h = _player(client, "look@example.com", goal="looking")
        vid = upload(client, h, blank_video, "Just curious")
        Worker(perceiver=fake_perceiver).run(drain=True)
        v = client.get(f"/v1/videos/{vid}", headers=headers(h)).json()
        assert v["status"] == "READY"  # the feedback is there
        me = client.get("/v1/me", headers=headers(h)).json()
        assert me["profile"]["goal"] == "looking"  # no goal change
        assert not me["settings"].get("planOptIn")
        wk = client.get("/v1/week", headers=headers(h)).json()
        assert wk["sessionsPerWeek"] == 0 and not [
            i for d in wk["days"] for i in d["items"] if i["kind"] == "pep"
        ]
        assert vid not in pitchside.posted(me["id"])  # not on Pitchside
        other = _player(client, "other@example.com", goal="fun")
        feed = client.get("/v1/feed", headers=headers(other)).json()
        assert vid not in str(feed)


def test_the_day_after_a_test_window_is_unchanged():
    # Guard: the focus-aware order only reorders due tests, it never adds one.
    old = datetime(2026, 11, 20, tzinfo=UTC)
    videos = [
        {"status": "READY", "clip_type": "drill", "drill": t, "created_at": old}
        for t in training.library()["tests"]
    ]
    assert training.tests_due(videos, MON, ["short_speed"]) == []
    assert training.tests_due(videos, MON + timedelta(days=30), ["short_speed"])[0] == "sprint_30m"


def test_same_source_but_different_conditions_stay_apart():
    """Stage 4 carry-over: comparable means the same drill, or the same kind of video."""

    def v(day: int, kind: str, value: float, drill: str | None = None) -> dict:
        return {
            "id": f"v{day}",
            "status": "READY",
            "clip_type": kind,
            "drill": drill,
            "created_at": datetime(2026, 11, day, tzinfo=UTC),
            "result": {"metrics": {"sprint_30m_s": value}},
        }

    videos = [
        v(25, "training", 4.9),
        v(20, "match", 4.6),
        v(15, "drill", 4.8, "agility_5105"),
        v(10, "drill", 5.0, "sprint_30m"),
        v(5, "drill", 5.2, "sprint_30m"),
    ]
    series = {n["conditions"]: n for n in progress.numbers(videos) if n["metric"] == "sprint_30m_s"}
    assert set(series) == {"test:sprint_30m", "test:agility_5105", "video:match", "video:training"}
    assert [r["value"] for r in series["test:sprint_30m"]["results"]] == [5.2, 5.0]
    assert series["video:match"]["conditionsLabel"] == "From matches"
    assert "Sprint test" in series["test:sprint_30m"]["conditionsNote"]


def test_a_session_moved_onto_a_team_day_is_allowed_and_made_light():
    with TestClient(app) as client:
        h = _player(client, "mover@example.com", goal="standout")
        client.post("/v1/events", json={"kind": "team", "weekdays": [1]}, headers=headers(h))  # Tuesday
        wk = client.get("/v1/week", headers=headers(h)).json()
        key = next(i["id"] for d in wk["days"] for i in d["items"] if i["kind"] == "pep")
        tue = (MON + timedelta(days=1)).isoformat()
        r = client.post(f"/v1/sessions/{key}/move", json={"to": tue}, headers=headers(h))
        assert r.status_code == 200  # the player's choice stands
        moved = next(i for d in r.json()["days"] for i in d["items"] if i["id"] == key)
        assert moved["mode"] == "light" and moved["moved"]
