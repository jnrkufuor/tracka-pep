"""
Player data: accounts, profiles, videos and login sessions.

These tables share the database (and SQLAlchemy `metadata`) with the job
queue in pep/db.py. A player's video points at the job that analysed it
(`videos.job_id`), so the analysis result lives in exactly one place.

Built to grow: scouts, clubs and opportunities will be new tables that
reference `users.id`, not changes to these. See docs/handbook/02-designing-a-system.md.
"""

from __future__ import annotations

import uuid
from datetime import date, datetime
from typing import Any

from sqlalchemy import (
    JSON,
    Boolean,
    Column,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Integer,
    String,
    Table,
    Text,
    delete,
    insert,
    select,
    update,
)

from .. import db
from . import details, thumbs, training  # noqa: F401  (their tables must exist before delete_user walks them)

users = Table(
    "users",
    db.metadata,
    Column("id", String(36), primary_key=True),
    Column("email", String(254), nullable=False, unique=True, index=True),
    Column("password_hash", String(255), nullable=False),
    Column("role", String(16), nullable=False, default="player"),  # later: "scout", "coach", "admin"
    Column("created_at", DateTime(timezone=True), nullable=False),
)

profiles = Table(
    "profiles",
    db.metadata,
    Column("user_id", String(36), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True),
    Column("display_name", String(80), nullable=False, default=""),
    Column("birth_date", Date),
    Column("sex", String(8)),  # "male" | "female": which norms to compare with
    Column("height_m", Float),
    Column("positions", JSON, nullable=False, default=list),
    Column("foot", String(8)),  # "left" | "right" | "both"
    Column("region", String(40)),
    Column("club", String(80)),
    Column("bio", Text),
    Column("guardian_email", String(254)),
    Column("guardian_consent", Boolean, nullable=False, default=False),
    Column("settings", JSON, nullable=False, default=dict),
    Column("updated_at", DateTime(timezone=True), nullable=False),
)

videos = Table(
    "videos",
    db.metadata,
    Column("id", String(36), primary_key=True),
    Column("user_id", String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True),
    Column("title", String(120), nullable=False, default=""),
    Column("video_key", String(255), nullable=False),
    Column("clip_type", String(16), nullable=False, default="match"),
    Column("drill", String(40)),
    Column("size_bytes", Integer),
    Column("job_id", String(36), index=True),
    Column("created_at", DateTime(timezone=True), nullable=False),
)

# Stage 7f: reviews the player bookmarked to keep (Pep > Video feedback >
# Saved). A new table that points at videos, so nothing about a video changes.
saved_reviews = Table(
    "saved_reviews",
    db.metadata,
    Column("video_id", String(36), ForeignKey("videos.id", ondelete="CASCADE"), primary_key=True),
    Column("user_id", String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True),
    Column("created_at", DateTime(timezone=True), nullable=False),
)


def saved_review_ids(uid: str) -> set[str]:
    """The videos whose review this player saved."""
    with db.engine().connect() as c:
        return {
            r.video_id
            for r in c.execute(select(saved_reviews.c.video_id).where(saved_reviews.c.user_id == uid))
        }


def save_review(uid: str, video_id: str, on: bool) -> None:
    """Save (or un-save) a review. Saving twice is the same as once."""
    with db.engine().begin() as c:
        c.execute(
            delete(saved_reviews).where(saved_reviews.c.video_id == video_id, saved_reviews.c.user_id == uid)
        )
        if on:
            c.execute(insert(saved_reviews).values(video_id=video_id, user_id=uid, created_at=db.now()))


# One row per refresh token handed out. Lets us log a device out (revoke) and
# detect a stolen token being reused (rotation): see auth.py.
# The app's upload queue retries when a connection drops. It sends its own id for
# each clip, so a retry that reaches us twice makes one clip, not two. This is an
# IDEMPOTENCY KEY (handbook chapter 10): doing it again changes nothing.
upload_keys = Table(
    "upload_keys",
    db.metadata,
    Column("user_id", String(36), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True),
    Column("client_id", String(40), primary_key=True),
    Column("video_id", String(36), ForeignKey("videos.id", ondelete="CASCADE"), nullable=False),
)

sessions = Table(
    "sessions",
    db.metadata,
    Column("id", String(36), primary_key=True),
    Column("user_id", String(36), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True),
    Column("expires_at", DateTime(timezone=True), nullable=False),
    Column("revoked", Boolean, nullable=False, default=False),
    Column("created_at", DateTime(timezone=True), nullable=False),
)

DEFAULT_SETTINGS: dict[str, Any] = {
    "units": "kmh",  # "kmh" | "mph"
    "coachNotes": True,  # AI-written notes on each clip
    "notifyWhenReady": True,
    "shareWithScouts": False,  # for the future scouting app; off until the player opts in
    "mainColour": "volt",  # Settings › Main colour: the "you" colour (Pep purple and warning gold never change)
    "reduceMotion": False,  # Settings › Accessibility: less movement, on top of the phone's own setting
    "cardColour": "warm",  # Settings › Customise › Card colour: "warm", "app" (the main colour) or a colour
    "haptics": False,  # Settings › Accessibility: a small buzz on taps; off unless the player turns it on
    "uploadOnWifiOnly": True,  # Settings › Your data: mobile data is expensive, so clips wait for Wi-Fi by default
    "sessionsPerWeek": 3,  # Pep sessions fitted around the player's own football each week
    "kit": ["ball"],  # what the player has: ball, wall, space, cones, gym (Pep picks drills they can do)
    "pepVoice": "coach",  # "street" (local football talk) or "coach" (plain coaching words)
}


def new_id() -> str:
    return str(uuid.uuid4())


# ---------------------------------------------------------------- users


def create_user(email: str, password_hash: str) -> dict:
    uid = new_id()
    now = db.now()
    with db.engine().begin() as c:
        c.execute(
            insert(users).values(
                id=uid, email=email, password_hash=password_hash, role="player", created_at=now
            )
        )
        c.execute(
            insert(profiles).values(
                user_id=uid,
                display_name="",
                positions=[],
                settings=DEFAULT_SETTINGS,
                guardian_consent=False,
                updated_at=now,
            )
        )
    return {"id": uid, "email": email, "role": "player"}


def user_by_email(email: str) -> dict | None:
    with db.engine().connect() as c:
        row = c.execute(select(users).where(users.c.email == email)).first()
        return dict(row._mapping) if row else None


def user_by_id(uid: str) -> dict | None:
    with db.engine().connect() as c:
        row = c.execute(select(users).where(users.c.id == uid)).first()
        return dict(row._mapping) if row else None


def delete_user(uid: str) -> list[str]:
    """Deletes the account and everything in it. Returns storage keys to delete."""
    keys: list[str] = []
    with db.engine().begin() as c:
        for v in c.execute(select(videos).where(videos.c.user_id == uid)):
            keys.append(v.video_key)
            # The cover the API made for a clip Pep didn't watch (thumbs.py).
            for t in c.execute(select(thumbs.video_thumbs).where(thumbs.video_thumbs.c.video_id == v.id)):
                keys.append(t.thumb_key)
            c.execute(delete(thumbs.video_thumbs).where(thumbs.video_thumbs.c.video_id == v.id))
            if v.job_id:
                job = c.execute(select(db.jobs).where(db.jobs.c.id == v.job_id)).first()
                if job is not None:
                    keys += [k for k in (job.overlay_key, job.thumb_key) if k]
                c.execute(delete(db.jobs).where(db.jobs.c.id == v.job_id))
                c.execute(delete(db.ratings).where(db.ratings.c.job_id == v.job_id))
        # Files that aren't videos: the profile photo (pep/players/photos.py).
        photo = db.metadata.tables.get("profile_photos")
        if photo is not None:
            keys += [r.photo_key for r in c.execute(select(photo.c.photo_key).where(photo.c.user_id == uid))]
        # Every row in every table that points at this user, children first
        # (SQLite doesn't enforce ON DELETE CASCADE unless asked to). Found from the
        # foreign keys themselves, so a new feature's table is covered the day it's
        # added: nothing to remember here. (Words to know: *metadata reflection*.)
        for table in reversed(db.metadata.sorted_tables):
            for col in table.c:
                if table is not users and any(fk.column is users.c.id for fk in col.foreign_keys):
                    c.execute(delete(table).where(col == uid))
        c.execute(delete(users).where(users.c.id == uid))
    return keys


# ---------------------------------------------------------------- profiles


def get_profile(uid: str) -> dict:
    with db.engine().connect() as c:
        row = c.execute(select(profiles).where(profiles.c.user_id == uid)).one()
    p = dict(row._mapping)
    p["settings"] = {**DEFAULT_SETTINGS, **(p.get("settings") or {})}
    return p


def update_profile(uid: str, values: dict) -> dict:
    if values:
        with db.engine().begin() as c:
            c.execute(update(profiles).where(profiles.c.user_id == uid).values(**values, updated_at=db.now()))
    return get_profile(uid)


# Goals whose plan is opt-in (Casual) or off (Explorer): UX spec v1.1 §5, §11.
# Stage 7: Get discovered and Find my game are profile- and community-first, so
# their plan is opt-in too. Improve my game plans by default (0 sessions turns it off).
PLAN_OPT_IN_GOALS = ("fun", "discover", "play")
PLAN_OFF_GOALS = ("looking",)


def plan_sessions(settings: dict, goal: str | None) -> int:
    """How many Pep sessions to plan this week, after the goal's plan rule.

    Concept: an OPT-IN default. Casual players get no scheduled training unless
    they asked for it (settings.planOptIn, set when they choose sessions);
    Explorers get none at all. Every other goal plans by default. The stored
    `sessionsPerWeek` is never changed by this, so switching goals back keeps
    the number the player picked (handbook chapter 09, exercise 23).
    """
    per_week = int(settings.get("sessionsPerWeek", 3))
    if goal in PLAN_OFF_GOALS:
        return 0
    if goal in PLAN_OPT_IN_GOALS and not settings.get("planOptIn"):
        return 0
    return per_week


def sessions_for(uid: str) -> int:
    """plan_sessions for a player, reading their settings and goal."""
    return plan_sessions(get_profile(uid)["settings"], details.get(uid).get("goal"))


def age_on(birth: date | None, today: date | None = None) -> int | None:
    if birth is None:
        return None
    today = today or date.today()
    return today.year - birth.year - ((today.month, today.day) < (birth.month, birth.day))


# ---------------------------------------------------------------- videos


def add_video(
    uid: str,
    video_id: str,
    title: str,
    key: str,
    clip_type: str,
    drill: str | None,
    size: int,
    job_id: str | None,
) -> None:
    with db.engine().begin() as c:
        c.execute(
            insert(videos).values(
                id=video_id,
                user_id=uid,
                title=title,
                video_key=key,
                clip_type=clip_type,
                drill=drill,
                size_bytes=size,
                job_id=job_id,
                created_at=db.now(),
            )
        )


def set_video_job(uid: str, video_id: str, job_id: str) -> None:
    """A saved clip goes to Pep later: link it to its analysis job."""
    with db.engine().begin() as c:
        c.execute(
            update(videos).where(videos.c.user_id == uid, videos.c.id == video_id).values(job_id=job_id)
        )


def video_for_client_id(uid: str, client_id: str) -> str | None:
    with db.engine().connect() as c:
        row = c.execute(
            select(upload_keys.c.video_id).where(
                upload_keys.c.user_id == uid, upload_keys.c.client_id == client_id
            )
        ).first()
    return row[0] if row else None


def remember_client_id(uid: str, client_id: str, video_id: str) -> None:
    with db.engine().begin() as c:
        c.execute(insert(upload_keys).values(user_id=uid, client_id=client_id, video_id=video_id))


def video_status(v: dict) -> str:
    """
    A clip's status as the player sees it. The stored row only has the
    analysis job's status, so a clip saved without Pep (no job) has none:
    that's SAVED. A clip with a job that hasn't reported yet is QUEUED.
    """
    return v.get("status") or ("QUEUED" if v.get("job_id") else "SAVED")


def list_videos(uid: str, limit: int = 200) -> list[dict]:
    """The player's videos, newest first, each joined with its analysis job."""
    q = (
        select(videos, db.jobs.c.status, db.jobs.c.result, db.jobs.c.thumb_key, db.jobs.c.overlay_key)
        .select_from(videos.outerjoin(db.jobs, videos.c.job_id == db.jobs.c.id))
        .where(videos.c.user_id == uid)
        .order_by(videos.c.created_at.desc())
        .limit(limit)
    )
    with db.engine().connect() as c:
        return with_covers([_aware(dict(r._mapping)) for r in c.execute(q)])


def with_covers(rows: list[dict]) -> list[dict]:
    """Fill in the cover the API made for clips Pep didn't watch (thumbs.py)."""
    from . import thumbs

    missing = [r["id"] for r in rows if not r.get("thumb_key")]
    made = thumbs.keys(missing)
    for r in rows:
        if not r.get("thumb_key") and r["id"] in made:
            r["thumb_key"] = made[r["id"]]
    return rows


def get_video(uid: str, video_id: str) -> dict | None:
    q = (
        select(
            videos,
            db.jobs.c.status,
            db.jobs.c.result,
            db.jobs.c.thumb_key,
            db.jobs.c.overlay_key,
            db.jobs.c.error,
        )
        .select_from(videos.outerjoin(db.jobs, videos.c.job_id == db.jobs.c.id))
        .where(videos.c.user_id == uid, videos.c.id == video_id)
    )
    with db.engine().connect() as c:
        row = c.execute(q).first()
    return with_covers([_aware(dict(row._mapping))])[0] if row else None


def rename_video(uid: str, video_id: str, title: str) -> bool:
    with db.engine().begin() as c:
        res = c.execute(
            update(videos).where(videos.c.user_id == uid, videos.c.id == video_id).values(title=title)
        )
        return res.rowcount == 1


def delete_video(uid: str, video_id: str) -> list[str]:
    v = get_video(uid, video_id)
    if v is None:
        return []
    keys = [k for k in (v["video_key"], v.get("thumb_key"), v.get("overlay_key")) if k]
    with db.engine().begin() as c:
        # Rows elsewhere that point at this clip first (portfolio, upload keys, posts...).
        for table in reversed(db.metadata.sorted_tables):
            for col in table.c:
                if table is not videos and any(fk.column is videos.c.id for fk in col.foreign_keys):
                    c.execute(delete(table).where(col == video_id))
        c.execute(delete(videos).where(videos.c.id == video_id))
        if v.get("job_id"):
            c.execute(delete(db.jobs).where(db.jobs.c.id == v["job_id"]))
    return keys


def _aware(d: dict) -> dict:
    if isinstance(d.get("created_at"), datetime) and d["created_at"].tzinfo is None:
        from datetime import UTC

        d["created_at"] = d["created_at"].replace(tzinfo=UTC)
    return d


# ---------------------------------------------------------------- sessions


def add_session(uid: str, expires_at: datetime) -> str:
    sid = new_id()
    with db.engine().begin() as c:
        c.execute(
            insert(sessions).values(
                id=sid, user_id=uid, expires_at=expires_at, revoked=False, created_at=db.now()
            )
        )
    return sid


def get_session(sid: str) -> dict | None:
    with db.engine().connect() as c:
        row = c.execute(select(sessions).where(sessions.c.id == sid)).first()
        return dict(row._mapping) if row else None


def revoke_session(sid: str) -> None:
    with db.engine().begin() as c:
        c.execute(update(sessions).where(sessions.c.id == sid).values(revoked=True))


def revoke_all_sessions(uid: str) -> None:
    with db.engine().begin() as c:
        c.execute(update(sessions).where(sessions.c.user_id == uid).values(revoked=True))
