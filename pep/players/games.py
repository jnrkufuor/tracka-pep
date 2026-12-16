"""
Games: a match, a casual game or a training that a player puts on at a pitch,
and other players saying they're interested (canvas: "Create an event",
"Event created", "Games at a pitch where you play").

    Host       any player can put a game on, at a pitch in their region. A
               game has a name, a kind, a start time and how many players it
               expects ("10 players"). One host, one pitch.
    Interest   other players in the same region tap "I'm interested". The
               game only ever shows a plain count ("10 interested"): never a
               list of who, never "6 of 10" or spots left. It isn't a booking.
    Where      every game belongs to a pitch, so "where you play" can show
               the games coming up at that pitch.

Safety rules this module keeps (tests/test_games.py checks them):
  - Under 18: hosting a game or saying you're interested needs the
    guardian's `games` yes (guardian.py), checked every time. Meeting other
    players in person is the guardian's call, not the app's.
  - Others see the host's shirt name, position, age group and region, like
    on Pitchside. Never the full name, never anyone's phone, and nobody can
    see WHO is interested, only how many.
  - No messages: the game's name and time are all a host can share. Names
    with phone numbers or emails are refused, like captions.
  - Blocking hides games both ways.

Concept: this is a small *many-to-many* relation (players ↔ games) kept in
its own table, with a count computed when it's read, so the number can never
drift out of step with the rows. See docs/handbook/02-designing-a-system.md.
"""

from __future__ import annotations

import uuid
from datetime import UTC, datetime, timedelta
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, ConfigDict, Field
from pydantic.alias_generators import to_camel
from sqlalchemy import (
    Boolean,
    Column,
    DateTime,
    ForeignKey,
    Integer,
    String,
    Table,
    delete,
    func,
    insert,
    select,
    update,
)

from .. import db
from . import auth, guardian, store
from .pitchside import author, blocked_between, has_contact_details, pitches, pitches_view

KINDS = ("match", "casual", "training", "other")
# How far back a game still shows after it started (a game in progress is still "on").
SHOW_AFTER_START = timedelta(hours=3)
MAX_AHEAD = timedelta(days=60)

games = Table(
    "games",
    db.metadata,
    Column("id", String(36), primary_key=True),
    Column("host_id", String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True),
    Column("pitch_id", String(36), ForeignKey("pitches.id", ondelete="CASCADE"), nullable=False, index=True),
    Column("title", String(60), nullable=False),
    Column("kind", String(12), nullable=False),  # match | casual | training | other
    Column("starts_at", DateTime(timezone=True), nullable=False, index=True),
    Column("players", Integer, nullable=False),  # how many the host expects
    Column("cancelled", Boolean, nullable=False, default=False),
    Column("created_at", DateTime(timezone=True), nullable=False),
)

game_interest = Table(
    "game_interest",
    db.metadata,
    Column("game_id", String(36), ForeignKey("games.id", ondelete="CASCADE"), primary_key=True),
    Column("user_id", String(36), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True),
    Column("created_at", DateTime(timezone=True), nullable=False),
)


def now() -> datetime:
    return datetime.now(UTC)


def _aware(d: datetime) -> datetime:
    return d if d.tzinfo else d.replace(tzinfo=UTC)


def _rows(q) -> list[dict]:
    with db.engine().connect() as c:
        return [dict(r._mapping) for r in c.execute(q)]


def may_join(uid: str) -> bool:
    """Hosting or showing interest: adults decide; under-18s need the guardian's `games` yes."""
    p = store.get_profile(uid)
    return guardian.allowed(uid, "games", store.age_on(p["birth_date"]), p["guardian_consent"])


def _pitch_map(ids: set[str]) -> dict[str, dict]:
    if not ids:
        return {}
    return {
        r["id"]: {
            "id": r["id"],
            "name": r["name"],
            "surface": r["surface"],
            "size": r["size"],
            "town": r["town"],
        }
        for r in _rows(select(pitches).where(pitches.c.id.in_(ids)))
    }


def views(rows: list[dict], viewer: str) -> list[dict]:
    """Games as the app shows them: a plain interested count, never who."""
    ids = [r["id"] for r in rows]
    counts = (
        {
            r["game_id"]: r["n"]
            for r in _rows(
                select(game_interest.c.game_id, func.count().label("n"))
                .where(game_interest.c.game_id.in_(ids))
                .group_by(game_interest.c.game_id)
            )
        }
        if ids
        else {}
    )
    mine = (
        {
            r["game_id"]
            for r in _rows(
                select(game_interest.c.game_id).where(
                    game_interest.c.game_id.in_(ids), game_interest.c.user_id == viewer
                )
            )
        }
        if ids
        else set()
    )
    where = _pitch_map({r["pitch_id"] for r in rows})
    return [
        {
            "id": r["id"],
            "title": r["title"],
            "kind": r["kind"],
            "startsAt": _aware(r["starts_at"]).isoformat(),
            "players": r["players"],
            "interested": counts.get(r["id"], 0),
            "interestedByMe": r["id"] in mine,
            "mine": r["host_id"] == viewer,
            "pitch": where.get(r["pitch_id"]),
            "host": author(r["host_id"]),
        }
        for r in rows
    ]


def _visible(viewer: str, q) -> list[dict]:
    """Upcoming, not cancelled, not from or to a blocked player."""
    hide = blocked_between(viewer)
    rows = _rows(
        q.where(games.c.cancelled.is_(False), games.c.starts_at >= now() - SHOW_AFTER_START).order_by(
            games.c.starts_at
        )
    )
    return [r for r in rows if r["host_id"] not in hide]


def near_you(viewer: str) -> list[dict]:
    """Games coming up at the pitches in your region (the ones Near you lists)."""
    ids = [p["id"] for p in pitches_view(viewer)["pitches"]]
    if not ids:
        return []
    return views(_visible(viewer, select(games).where(games.c.pitch_id.in_(ids))), viewer)


def at_pitch(viewer: str, pitch_id: str) -> list[dict]:
    return views(_visible(viewer, select(games).where(games.c.pitch_id == pitch_id)), viewer)


def my_places(viewer: str) -> list[dict]:
    """
    "Where you usually play" (canvas: Me for casual players): the pitches of the
    games you hosted or were interested in, most-used first, each with how many
    games are coming up there now.
    """
    hosted = _rows(select(games.c.pitch_id).where(games.c.host_id == viewer))
    joined = _rows(
        select(games.c.pitch_id)
        .select_from(game_interest.join(games, game_interest.c.game_id == games.c.id))
        .where(game_interest.c.user_id == viewer)
    )
    used: dict[str, int] = {}
    for r in hosted + joined:
        used[r["pitch_id"]] = used.get(r["pitch_id"], 0) + 1
    where = _pitch_map(set(used))
    out = []
    for pid, n in sorted(used.items(), key=lambda x: -x[1]):
        if pid not in where:
            continue
        coming = len(_visible(viewer, select(games).where(games.c.pitch_id == pid)))
        out.append({**where[pid], "games": n, "comingUp": coming})
    return out


def _game(gid: str) -> dict:
    rows = _rows(select(games).where(games.c.id == gid))
    if not rows or rows[0]["cancelled"]:
        raise HTTPException(404, "No such game.")
    return rows[0]


# ---------------------------------------------------------------- routes

router = APIRouter(tags=["player app: games"])


class Body(BaseModel):
    model_config = ConfigDict(alias_generator=to_camel, populate_by_name=True, extra="forbid")


class GameIn(Body):
    title: str = Field(min_length=3, max_length=60)
    kind: Literal["match", "casual", "training", "other"] = "casual"
    pitch_id: str = Field(max_length=36)
    starts_at: datetime
    players: int = Field(ge=2, le=40)


def _need_guardian(uid: str) -> None:
    if not may_join(uid):
        raise HTTPException(403, "Ask your guardian first: under-18s need their yes to join games.")


@router.get("/games")
def list_games(user: dict = Depends(auth.current_user)) -> dict:
    age = store.age_on(store.get_profile(user["id"])["birth_date"])
    return {
        "games": near_you(user["id"]),
        "canJoin": may_join(user["id"]),
        # Added field (Stage 6): may this player put a game on? Never under 18.
        "canHost": may_join(user["id"]) and not (age is not None and age < 18),
        "places": my_places(user["id"]),
    }


@router.get("/pitches/{pid}/games")
def pitch_games(pid: str, user: dict = Depends(auth.current_user)) -> dict:
    where = _pitch_map({pid})
    if pid not in where:
        raise HTTPException(404, "No such pitch.")
    return {"pitch": where[pid], "games": at_pitch(user["id"], pid), "canJoin": may_join(user["id"])}


@router.post("/games", status_code=201)
def create_game(body: GameIn, user: dict = Depends(auth.current_user)) -> dict:
    uid = user["id"]
    _need_guardian(uid)
    # Joining and organising are different (Stage 6 review): a public game
    # tells strangers where and when to meet. No safe policy for under-18
    # hosts exists yet, so they can join games (with the guardian's games
    # yes) but not put them on. Never inferred from any sharing approval.
    age = store.age_on(store.get_profile(uid)["birth_date"])
    if age is not None and age < 18:
        raise HTTPException(403, "Players under 18 can join games but can't put them on yet.")
    if has_contact_details(body.title):
        raise HTTPException(422, "Keep phone numbers and emails out of the name.")
    if body.pitch_id not in {p["id"] for p in pitches_view(uid)["pitches"]}:
        raise HTTPException(422, "Pick a pitch near you.")
    starts = _aware(body.starts_at)
    if starts < now() - timedelta(minutes=5) or starts > now() + MAX_AHEAD:
        raise HTTPException(422, "Pick a time in the next 60 days.")
    gid = str(uuid.uuid4())
    with db.engine().begin() as c:
        c.execute(
            insert(games).values(
                id=gid,
                host_id=uid,
                pitch_id=body.pitch_id,
                title=body.title.strip(),
                kind=body.kind,
                starts_at=starts,
                players=body.players,
                cancelled=False,
                created_at=now(),
            )
        )
    return views([_game(gid)], uid)[0]


@router.get("/games/{gid}")
def get_game(gid: str, user: dict = Depends(auth.current_user)) -> dict:
    g = _game(gid)
    if g["host_id"] in blocked_between(user["id"]):
        raise HTTPException(404, "No such game.")
    return views([g], user["id"])[0]


@router.delete("/games/{gid}", status_code=204)
def cancel_game(gid: str, user: dict = Depends(auth.current_user)) -> None:
    g = _game(gid)
    if g["host_id"] != user["id"]:
        raise HTTPException(404, "No such game.")
    with db.engine().begin() as c:
        c.execute(update(games).where(games.c.id == gid).values(cancelled=True))


@router.put("/games/{gid}/interest")
def interested(gid: str, user: dict = Depends(auth.current_user)) -> dict:
    uid = user["id"]
    g = _game(gid)
    if g["host_id"] in blocked_between(uid):
        raise HTTPException(404, "No such game.")
    _need_guardian(uid)
    have = _rows(select(game_interest).where(game_interest.c.game_id == gid, game_interest.c.user_id == uid))
    if not have and g["host_id"] != uid:
        with db.engine().begin() as c:
            c.execute(insert(game_interest).values(game_id=gid, user_id=uid, created_at=now()))
    return views([g], uid)[0]


@router.delete("/games/{gid}/interest")
def not_interested(gid: str, user: dict = Depends(auth.current_user)) -> dict:
    g = _game(gid)
    with db.engine().begin() as c:
        c.execute(
            delete(game_interest).where(game_interest.c.game_id == gid, game_interest.c.user_id == user["id"])
        )
    return views([g], user["id"])[0]
