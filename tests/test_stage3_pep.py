"""
Stage 3, Pep (UX spec v1.1 §5, §7): no unvalidated bands or comparisons
anywhere the player can see (D3), and a plan that respects the player's own
team, their countdown day and their kit.
"""

from __future__ import annotations

from datetime import date, timedelta

import pytest
from fastapi.testclient import TestClient
from test_player_api import complete_profile, headers, signup

from pep.api.app import app
from pep.players import skill_areas as sa
from pep.players import training, training_routes

MON = date(2026, 11, 23)  # a Monday
DAYS = [MON + timedelta(days=i) for i in range(7)]


@pytest.fixture(autouse=True)
def fixed_today(monkeypatch):
    monkeypatch.setattr(training_routes, "_today", lambda: MON)


def ev(kind: str, weekdays: list[int]) -> dict:
    return {"kind": kind, "weekdays": weekdays, "on_date": None}


# ---------------------------------------------------------------- bands (D3)


def test_bands_are_switched_off_but_the_maths_is_kept():
    assert sa.SHOW_BANDS is False
    assert sa.band_for(95)  # the norms code is still there for later
    areas = {
        "comparedWith": "U17 players",
        "groups": [{"name": "Body", "items": [{"id": "x", "band": "strong"}]}],
    }
    out = sa.public_bands(areas)
    assert out["comparedWith"] == "" and out["groups"][0]["items"][0]["band"] is None
    assert areas["groups"][0]["items"][0]["band"] == "strong"  # the input isn't changed


def test_no_band_or_comparison_leaves_the_server():
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h, consent=True)
        coach = client.get("/v1/coach", headers=headers(h)).json()
        focus = client.get("/v1/focus", headers=headers(h)).json()
        ch = client.get("/v1/challenges", headers=headers(h)).json()
        assert coach["skillAreas"]["comparedWith"] == ""
        assert all(i["band"] is None for g in coach["skillAreas"]["groups"] for i in g["items"])
        assert focus["comparedWith"] == "" and all(f["band"] is None for f in focus["focus"])
        assert ch["comparedWith"] == "" and ch["thisWeek"]["band"] is None
        assert all(p["band"] is None for p in ch["past"])


# ---------------------------------------------------------------- the plan


def test_team_days_are_commitments_not_free_slots():
    # Team Mon to Thu, match Saturday: only Sunday is free (Friday is the day before).
    picked = training.place_sessions(DAYS, [ev("team", [0, 1, 2, 3]), ev("match", [5])], 3)
    assert [d.weekday() for d in picked] == [6]


def test_other_football_still_counts_as_a_possible_day():
    # A school PE day or a casual game isn't the team: Pep may still use it.
    picked = training.place_sessions(DAYS, [ev("school", [0, 1, 2, 3, 4, 5, 6])], 2)
    assert len(picked) == 2


def test_a_countdown_day_is_kept_clear():
    picked = training.place_sessions(DAYS, [], 7, blocked={DAYS[3]})
    assert DAYS[3] not in picked and len(picked) == 6


def test_after_a_match_and_before_a_countdown_day_sessions_are_light():
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h, consent=True)
        # A Wednesday match; trials the next Monday (outside this week, so the
        # weekend before is the light run-in).
        client.post("/v1/events", json={"kind": "match", "weekdays": [2]}, headers=headers(h))
        trials = (MON + timedelta(days=7)).isoformat()
        client.patch(
            "/v1/me",
            json={
                "settings": {
                    "sessionsPerWeek": 6,
                    "countdown": {"title": "Trials", "date": trials, "kind": "school"},
                }
            },
            headers=headers(h),
        )
        wk = client.get("/v1/week", headers=headers(h)).json()
        modes = {d["date"]: i["mode"] for d in wk["days"] for i in d["items"] if i["kind"] == "pep"}
        thu = (MON + timedelta(days=3)).isoformat()  # the day after the match
        sat, sun = (MON + timedelta(days=5)).isoformat(), (MON + timedelta(days=6)).isoformat()
        assert modes.get(thu) == "light"
        assert modes.get(sat) == "light" and modes.get(sun) == "light"


def test_an_event_can_be_once_or_every_week():
    """Stage 7f: "Just once" is one date; switching to "every week" clears it."""
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h, consent=True)
        wed = (MON + timedelta(days=2)).isoformat()
        e = client.post(
            "/v1/events", json={"kind": "match", "onDate": wed, "time": "15:00"}, headers=headers(h)
        ).json()
        assert e["weekdays"] == [] and e["onDate"] == wed
        e = client.patch(f"/v1/events/{e['id']}", json={"weekdays": [5]}, headers=headers(h)).json()
        assert e["weekdays"] == [5] and e["onDate"] is None
        e = client.patch(f"/v1/events/{e['id']}", json={"onDate": wed}, headers=headers(h)).json()
        assert e["weekdays"] == [] and e["onDate"] == wed


def test_the_countdown_day_shows_on_the_calendar():
    """Stage 7e: adding a trial or match date puts it on that day of the week
    (a new `countdown` field, so installed apps that don't know it ignore it)."""
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h, consent=True)
        wed = (MON + timedelta(days=2)).isoformat()
        client.patch(
            "/v1/me",
            json={"settings": {"countdown": {"title": "Barcelona v Real", "date": wed, "kind": "match"}}},
            headers=headers(h),
        )
        wk = client.get("/v1/week", headers=headers(h)).json()
        by_day = {d["date"]: d["countdown"] for d in wk["days"]}
        assert by_day[wed] == {"title": "Barcelona v Real", "kind": "match"}
        assert all(v is None for k, v in by_day.items() if k != wed)
        # Cleared: gone from the calendar too.
        client.patch(
            "/v1/me", json={"settings": {"countdown": {"title": "", "kind": "other"}}}, headers=headers(h)
        )
        wk = client.get("/v1/week", headers=headers(h)).json()
        assert all(d["countdown"] is None for d in wk["days"])


def test_sessions_only_pick_drills_the_player_has_kit_for():
    lib = training.library()
    focus = [{"id": a, "name": a} for d in lib["drills"] for a in d["areas"]][:4]
    plan = training.session_plan("k", "normal", focus, kit=["ball"])
    for step in plan["steps"]:
        drill = next((d for d in lib["drills"] if d["id"] == step["id"]), None)
        if drill:
            assert training.can_do(drill, ["ball"]), step["id"]
