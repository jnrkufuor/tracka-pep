"""
Home's progress cards (canvas: Home): how your timed tests changed, your
training streak, and how ready your profile is for an academy.

All of it is DERIVED from what's already stored (clips, results, the training
log), like the week and the review: nothing new to keep in step.

    Your progress     first and latest result of each timed test, and what
                      the change means in plain words ("about 2 metres ahead
                      over 30 m"). Numbers come from measurement only.
    Training streak   weeks in a row you did every session Pep planned.
                      Growth, not a finish line: there's no "week 3 of 8".
    Academy-ready     five things academies look for in a profile, ticked
                      off from your own data. Only shown for that goal.
"""

from __future__ import annotations

from datetime import date, timedelta
from typing import Any

from fastapi import APIRouter, Depends
from sqlalchemy import func, select

from .. import db
from . import auth, details, store, training
from .card import BESTS

STREAK_WEEKS = 26


def test_progress(videos: list[dict]) -> list[dict]:
    """For each timed test with 2+ results: first, latest, and whether it got better."""
    out = []
    for metric, (label, unit, lower) in BESTS.items():
        series = [
            (v["created_at"].date(), float(v["result"]["metrics"][metric]))
            for v in reversed(videos)  # oldest first
            if v.get("status") == "READY"
            and ((v.get("result") or {}).get("metrics") or {}).get(metric) is not None
        ]
        if len(series) < 2:
            continue
        (d0, first), (d1, latest) = series[0], series[-1]
        change = latest - first
        better = change < 0 if lower else change > 0
        weeks = max(1, round((d1 - d0).days / 7))
        line = None
        if metric == "sprint_30m_s" and better:
            # Same race, two runners: the faster one is ahead by (speed × time saved).
            metres = 30 / latest * abs(change)
            line = f"Over a 30 m race, that puts you about {metres:.0f} metre{'s' if round(metres) != 1 else ''} ahead of where you were."
        out.append(
            {
                "metric": metric,
                "label": label,
                "unit": unit,
                "first": round(first, 2),
                "latest": round(latest, 2),
                "change": round(abs(change), 2),
                "better": better,
                "weeks": weeks,
                "line": line,
                "count": len(series),
            }
        )
    return out


def streak(uid: str, today: date, per_week: int, videos: list[dict]) -> dict:
    """Weeks in a row (before this one) where every planned Pep session was done."""
    if per_week <= 0:
        return {"weeks": 0, "best": 0, "thisWeek": None}
    run = best = 0
    current = None
    monday = training.monday_of(today)
    first = True
    for i in range(1, STREAK_WEEKS + 1):
        start = monday - timedelta(weeks=i)
        wk = training.week(uid, start, today, per_week, videos)
        pep = [it for d in wk["days"] for it in d["items"] if it["kind"] == "pep"]
        hit = (
            bool(pep)
            and all(it["status"] in ("done", "skipped") for it in pep)
            and any(it["status"] == "done" for it in pep)
        )
        if hit:
            run += 1
            best = max(best, run)
        else:
            if first:
                current = run
                first = False
            run = 0
    if first:
        current = run
    wk = training.week(uid, monday, today, per_week, videos)
    pep = [it for d in wk["days"] for it in d["items"] if it["kind"] == "pep"]
    return {
        "weeks": current or 0,
        "best": max(best, current or 0),
        "thisWeek": {"done": sum(it["status"] == "done" for it in pep), "planned": len(pep)},
    }


def rings(uid: str, today: date, per_week: int, videos: list[dict]) -> list[dict]:
    """
    "Your progress" rings (canvas: Home): one ring per kind of thing in the
    week the player planned, Train, Pep tests and Matches. The goal is the
    plan, not a number we picked. A kind with nothing planned is left out, so
    there are three rings at most. Doing more than planned is fine: `done`
    can pass `planned` and the app draws a second lap.
    """
    monday = training.monday_of(today)
    wk = training.week(uid, monday, today, per_week, videos)
    items = [(date.fromisoformat(d["date"]), it) for d in wk["days"] for it in d["items"]]
    pep = [it for _, it in items if it["kind"] == "pep"]
    tests = [it for _, it in items if it["kind"] == "test"]
    tested = [
        v
        for v in videos
        if v.get("clip_type") == "drill"
        and v.get("drill") in training.library()["tests"]
        and training.monday_of(v["created_at"].date()) == monday
    ]
    matches = [d for d, it in items if it["kind"] == "match"]
    out: list[dict[str, Any]] = [
        {
            "kind": "train",
            "label": "Train",
            "planned": len(pep),
            "done": sum(it["status"] == "done" for it in pep),
        },
        {"kind": "tests", "label": "Pep tests", "planned": max(len(tests), len(tested)), "done": len(tested)},
        {
            "kind": "matches",
            "label": "Matches",
            "planned": len(matches),
            "done": sum(d <= today for d in matches),
        },
    ]
    return [r for r in out if r["planned"] > 0]


EASY_DAYS = 2  # rest your legs before the day


def countdown(settings: dict, today: date) -> dict | None:
    """
    The countdown card (canvas: Home, "Countdown card: one card for any
    date"): days left to a day you're working towards, and what each day is
    for. Train hard until the last two days, then go easy so your legs are
    fresh. Gone once the day has passed.
    """
    c = settings.get("countdown") or {}
    if not c.get("title") or not c.get("date"):
        return None
    day = date.fromisoformat(str(c["date"]))
    left = (day - today).days
    if left < 0:
        return None
    days = []
    for i in range(left + 1):
        d = today + timedelta(days=i)
        plan = "day" if d == day else "easy" if (day - d).days <= EASY_DAYS else "train"
        days.append({"date": d.isoformat(), "plan": plan, "isToday": d == today})
    return {
        "title": c["title"],
        "kind": c.get("kind", "other"),
        "date": day.isoformat(),
        "daysLeft": left,
        "days": days,
    }


def readiness(uid: str, videos: list[dict]) -> dict:
    """Academy-ready profile: five things, each ticked from the player's own data."""
    from .pitchside import challenge_attempts

    p = store.get_profile(uid)
    d = details.get(uid)
    ready = [v for v in videos if v.get("status") == "READY"]
    with db.engine().connect() as c:
        tried = c.execute(
            select(func.count(func.distinct(challenge_attempts.c.challenge_id))).where(
                challenge_attempts.c.user_id == uid
            )
        ).scalar_one()
    steps = [
        (
            "tests",
            "Baseline tests",
            any(v["clip_type"] == "drill" and v.get("drill") in training.library()["tests"] for v in ready),
        ),
        ("reads", "Clips with Pep's read", len(ready) >= 3),
        ("details", "Your profile details", bool(p["positions"] and p["height_m"] and d["shirt_name"])),
        ("match", "A full-match clip", any(v["clip_type"] == "match" for v in ready)),
        ("challenges", "Challenge results in 3 skill areas", tried >= 3),
    ]
    return {
        "steps": [{"id": i, "name": n, "done": ok} for i, n, ok in steps],
        "done": sum(ok for *_, ok in steps),
        "total": len(steps),
        "next": next((n for _, n, ok in steps if not ok), None),
    }


AREA_OF = {
    "sprint_30m_s": "Body",
    "split_10m_s": "Body",
    "agility_5105_s": "Body",
    "juggles_best": "Skills",
    "wall_passes_30s": "Skills",
}


# Measurements are only compared with others taken under the SAME conditions
# (UX spec v1.1 §7; Stage 3 refinement, then Stage 4 carry-over): not just
# "test or video", but the same standard drill, or the same kind of video. A
# 30 m sprint test, a sprint inside a shuttle drill, a match and a training
# session are four different conditions; each gets its own series and trend.
VIDEO_CONDITIONS = {
    "match": ("From matches", "From match videos: real games, so conditions vary"),
    "training": ("From training", "From training videos: conditions vary"),
    "highlight": ("From highlights", "From highlights: best moments only, so read them with care"),
}


def conditions_of(v: dict) -> tuple[str, str, str]:
    """(key, short label, note) for how this result was measured."""
    if v.get("clip_type") == "drill":
        drill = v.get("drill") or "drill"
        name = training.library()["tests"].get(drill, {}).get("name") or drill.replace("_", " ").capitalize()
        return f"test:{drill}", "Pep test", f"{name}: the same drill and set-up each time"
    kind = v.get("clip_type") or "match"
    label, note = VIDEO_CONDITIONS.get(kind, VIDEO_CONDITIONS["match"])
    return f"video:{kind}", label, note


def skills_of(metric: str) -> list[str]:
    """The skill ids whose measurements include [metric] (the catalogue)."""
    from .skill_areas import catalogue

    return [i["id"] for g in catalogue()["groups"] for i in g["items"] if metric in i.get("metrics", [])]


def numbers(videos: list[dict]) -> list[dict]:
    """
    Your numbers (Pep › Progress and "One number"): every result Pep measured,
    per measurement AND per condition (which standard test, or which kind of
    video), oldest first. First, latest and best are within one series only, so
    a change is never worked out across incomparable results. Numbers come from
    measurement only.
    """
    out = []
    for metric, (label, unit, lower) in BESTS.items():
        groups: dict[str, dict] = {}
        for v in reversed(videos):  # oldest first
            value = ((v.get("result") or {}).get("metrics") or {}).get(metric)
            if v.get("status") != "READY" or value is None:
                continue
            key, short, note = conditions_of(v)
            g = groups.setdefault(key, {"label": short, "note": note, "results": []})
            g["results"].append(
                {
                    "date": v["created_at"].date().isoformat(),
                    "value": round(float(value), 2),
                    "source": "test" if v.get("clip_type") == "drill" else "clip",
                    "videoId": v["id"],
                }
            )
        # Standard tests first, then videos; a stable order.
        for key in sorted(groups, key=lambda k: (not k.startswith("test:"), k)):
            g = groups[key]
            values = [x["value"] for x in g["results"]]
            out.append(
                {
                    "metric": metric,
                    "conditions": key,
                    "conditionsLabel": g["label"],
                    "conditionsNote": g["note"],
                    "label": label,
                    "unit": unit,
                    "lower": lower,
                    "area": AREA_OF.get(metric, "Skills"),
                    # Stage 7g (added field): the skills this measurement
                    # feeds (skill_areas.json), so the app can find the
                    # results for the player's focus.
                    "skills": skills_of(metric),
                    "latest": values[-1],
                    "best": min(values) if lower else max(values),
                    "first": values[0],
                    "results": g["results"],
                }
            )
    return out


router = APIRouter(tags=["player app: home"])


@router.get("/progress")
def progress(user: dict = Depends(auth.current_user)) -> dict:
    uid = user["id"]
    videos = store.list_videos(uid)
    settings = store.get_profile(uid)["settings"]
    per_week = store.sessions_for(uid)
    today = date.today()
    return {
        "rings": rings(uid, today, per_week, videos),
        "numbers": numbers(videos),
        # Stage 7g (added field): the player's focus skills, so Progress can
        # lead with the results that measure them.
        "focus": [{"id": f["id"], "name": f["name"]} for f in training.focus_for(uid, videos)],
        "countdown": countdown(settings, today),
        "tests": test_progress(videos),
        "streak": streak(uid, today, per_week, videos),
        "readiness": readiness(uid, videos),
        "nextRetest": next(
            iter(training.tests_due(videos, today, [f["id"] for f in training.focus_for(uid, videos)])),
            None,
        ),
    }
