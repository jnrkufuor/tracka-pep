"""
The player API: what the Tracka mobile and web app talk to.

    POST   /v1/auth/signup          create an account          → tokens
    POST   /v1/auth/login           email + password           → tokens
    POST   /v1/auth/refresh         refresh token              → new tokens (rotation)
    POST   /v1/auth/logout          revoke this session
    GET    /v1/me                   account + profile + settings
    PATCH  /v1/me                   update profile / settings
    DELETE /v1/me                   delete the account and every video (privacy)
    GET    /v1/meta                 positions, regions, drills (for the app's forms)
    GET    /v1/videos               the player's library, newest first
    POST   /v1/videos               upload a clip (multipart) → queued for Pep
    GET    /v1/videos/{id}          one clip + its analysis
    PATCH  /v1/videos/{id}          rename
    DELETE /v1/videos/{id}          delete
    GET    /v1/coach                the coach summary across all clips + skillAreas (bands, Me tab)
    GET    /v1/opportunities        empty for now ("coming soon")
    …      /v1/week, /v1/sessions, /v1/events, /v1/health: training (see training_routes.py)

Versioned under /v1: once phones have the app installed you can't update
them all at once, so breaking changes go to /v2 while /v1 keeps working.
That's API VERSIONING, and mobile apps make it non-optional.

Every route below `Depends(current_user)` only sees the logged-in player's
own data: queries always filter by `user_id`. That's AUTHORISATION (what you
may do), as opposed to AUTHENTICATION (who you are).
"""

from __future__ import annotations

import datetime as _dt
import json
import re
import tempfile
import uuid
from datetime import date
from pathlib import Path
from typing import Literal

from fastapi import APIRouter, BackgroundTasks, Depends, File, Form, HTTPException, Request, UploadFile
from pydantic import BaseModel, ConfigDict, Field
from pydantic.alias_generators import to_camel

from .. import db
from ..config import settings
from ..contracts import POSITIONS, AnalysisRequest, Calibration, Point
from ..drills.runner import drill_catalogue
from ..log import get_logger
from ..storage import StorageDown, save, storage
from . import auth, details, guardian, photos, pitchside, review, sms, store
from .coach import summary
from .skill_areas import public_bands, skill_areas

log = get_logger(__name__)
router = APIRouter(prefix="/v1", tags=["player app"])

MAX_UPLOAD_BYTES = 300 * 1024 * 1024
EMAIL = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
GHANA_REGIONS = (
    "Ahafo",
    "Ashanti",
    "Bono",
    "Bono East",
    "Central",
    "Eastern",
    "Greater Accra",
    "North East",
    "Northern",
    "Oti",
    "Savannah",
    "Upper East",
    "Upper West",
    "Volta",
    "Western",
    "Western North",
)


class Body(BaseModel):
    model_config = ConfigDict(alias_generator=to_camel, populate_by_name=True, extra="forbid")


# ---------------------------------------------------------------- auth


class Credentials(Body):
    email: str = Field(max_length=254)
    password: str = Field(min_length=8, max_length=200)


class RefreshIn(Body):
    refresh_token: str


@router.post("/auth/signup", status_code=201)
def signup(body: Credentials) -> dict:
    email = body.email.strip().lower()
    if not EMAIL.match(email):
        raise HTTPException(422, "That doesn't look like an email address.")
    if store.user_by_email(email):
        raise HTTPException(409, "There's already an account with this email. Log in instead.")
    user = store.create_user(email, auth.hash_password(body.password))
    log.info("player.signup", user_id=user["id"])
    return auth.issue_tokens(user)


@router.post("/auth/login")
def login(body: Credentials) -> dict:
    user = store.user_by_email(body.email.strip().lower())
    # Same message whether the email or the password was wrong: don't reveal which emails have accounts.
    if user is None or not auth.check_password(body.password, user["password_hash"]):
        raise HTTPException(401, "Wrong email or password.")
    return auth.issue_tokens(user)


@router.post("/auth/refresh")
def refresh(body: RefreshIn) -> dict:
    return auth.refresh(body.refresh_token)


@router.post("/auth/logout", status_code=204)
def logout(body: RefreshIn) -> None:
    claims = auth.decode(body.refresh_token, "refresh")
    store.revoke_session(claims["sid"])


# ---------------------------------------------------------------- profile


BIRTH_DATE_LOCKED = "Your date of birth can't be changed in the app. If it's wrong, ask us to fix it."
UNDER18_PAUSED = (
    "Tracka isn't open to players under 18 yet. We'll open it once a parent or guardian "
    "can approve accounts by text."
)


class CountdownIn(Body):
    title: str = Field("", max_length=60)
    date: _dt.date | None = None  # module-qualified: the field's own name hides `date`
    kind: Literal["school", "academy", "trial", "match", "other"] = "other"


class HomeLayoutIn(Body):
    """One goal's Home, as the player set it in Customise (UX spec v1.1 §6)."""

    order: list[str] = Field(default_factory=list, max_length=20)
    hidden: list[str] = Field(default_factory=list, max_length=20)


class SettingsIn(Body):
    units: Literal["kmh", "mph"] | None = None
    coach_notes: bool | None = None
    notify_when_ready: bool | None = None
    share_with_scouts: bool | None = None
    # Design-system settings (added Nov 2026; new fields only, so installed apps keep working).
    main_colour: Literal["volt", "blue", "pink", "ice", "aqua"] | None = None
    reduce_motion: bool | None = None
    upload_on_wifi_only: bool | None = None
    sessions_per_week: int | None = Field(
        None, ge=0, le=6
    )  # how many Pep sessions to fit around your football
    # Casual mode: the player asked for a plan (stage 2 refinement). Choosing a
    # number of sessions sets it too; see store.plan_sessions.
    plan_opt_in: bool | None = None
    # Explore: the player turned their optional player card on (UX spec v1.1
    # D6). Players with other goals always have one; this never shares it.
    player_card: bool | None = None
    # Onboarding v2: what kit the player has, and how Pep talks to them.
    kit: list[Literal["ball", "wall", "space", "cones", "gym"]] | None = Field(None, max_length=5)
    pep_voice: Literal["street", "coach"] | None = None
    # Pitchside: show up when players search (under 18 also needs the guardian's yes)
    findable: bool | None = None
    notify_opportunities: bool | None = None  # "Tell me when there's one near me"
    # Settings › Notifications: kind → on (tips, reviews, reminders, events, respect)
    notifications: dict[Literal["tips", "reviews", "reminders", "events", "respect"], bool] | None = None
    quiet_hours: bool | None = None  # 9 pm to 7 am; always on for under-18s
    # Home: the cards shown, in order (Customise home). Unknown ids are ignored by the app.
    # Kept for installed apps; since Stage 2 the app saves home_layouts instead.
    home_cards: list[str] | None = Field(None, max_length=20)
    # Stage 2: each goal's own Home (order, and cards taken off), so switching goals
    # never loses a layout. Merged one goal at a time.
    home_layouts: (
        dict[
            Literal[
                "fun", "school", "academy", "standout", "better", "looking", "discover", "improve", "play"
            ],
            HomeLayoutIn,
        ]
        | None
    ) = None
    # Settings › Accessibility
    text_size: Literal["s", "m", "l", "xl"] | None = None
    high_contrast: bool | None = None
    # Settings › Accessibility: a small buzz on taps. Off by default (Stage 7f:
    # the owner doesn't like it, and many players won't either).
    haptics: bool | None = None
    # Settings › Customise › Card colour (round 11): the player card's own
    # colour. "warm" is the original mesh; "app" follows the main colour.
    card_colour: Literal["warm", "app", "volt", "blue", "pink", "ice", "aqua"] | None = None
    tour_seen: bool | None = None  # Pep's tour ("Show me around") was shown
    # Stage 7, Improve my game: how the player usually plays. Pep picks Steady,
    # Push or Trial-ready from this and the countdown; nothing is set if skipped.
    plays_with: Literal["friends", "team", "alone", "starting"] | None = None
    # Home's countdown card: a day you're working towards (trials, an open day).
    # An empty title clears it.
    countdown: CountdownIn | None = None


class ProfileIn(Body):
    display_name: str | None = Field(None, max_length=80)
    birth_date: date | None = None
    sex: Literal["male", "female"] | None = None
    height_m: float | None = Field(None, ge=1.0, le=2.3)
    positions: list[str] | None = Field(None, max_length=4)
    foot: Literal["left", "right", "both"] | None = None
    region: str | None = Field(None, max_length=40)
    club: str | None = Field(None, max_length=80)
    bio: str | None = Field(None, max_length=400)
    # Onboarding v2 (stored in player_details, a new table: see details.py)
    shirt_name: str | None = Field(None, max_length=20)
    shirt_number: int | None = Field(None, ge=1, le=99)
    town: str | None = Field(None, max_length=60)
    level: Literal["fun", "amateur", "school", "club", "academy", "pro"] | None = None
    goal: (
        Literal["fun", "school", "academy", "standout", "better", "looking", "discover", "improve", "play"]
        | None
    ) = None
    style: str | None = Field(None, max_length=40)
    weak_foot: int | None = Field(None, ge=1, le=5)
    guardian_phone: str | None = Field(None, max_length=24, pattern=r"^\+?[0-9 ]{7,20}$")
    guardian_relation: Literal["parent", "guardian", "coach"] | None = None
    casual: dict | None = None
    guardian_email: str | None = Field(None, max_length=254)
    guardian_consent: bool | None = None
    settings: SettingsIn | None = None


def _me(user: dict) -> dict:
    p = store.get_profile(user["id"])
    d = details.get(user["id"])
    age = store.age_on(p["birth_date"])
    return {
        "id": user["id"],
        "email": user["email"],
        "role": user["role"],
        "profile": {
            "displayName": p["display_name"],
            "birthDate": p["birth_date"].isoformat() if p["birth_date"] else None,
            "age": age,
            "sex": p["sex"],
            "heightM": p["height_m"],
            "positions": p["positions"] or [],
            "foot": p["foot"],
            "region": p["region"],
            "club": p["club"],
            "bio": p["bio"],
            "guardianEmail": p["guardian_email"],
            "guardianConsent": p["guardian_consent"],
            # onboarding v2 (new fields: older apps ignore them)
            "shirtName": d["shirt_name"],
            "shirtNumber": d["shirt_number"],
            "town": d["town"],
            "level": d["level"],
            "goal": d["goal"],
            "style": d["style"],
            "weakFoot": d["weak_foot"],
            "guardianPhone": d["guardian_phone"],
            "guardianRelation": d["guardian_relation"],
            "casual": d["casual"],
            # Your photo, only for you (pep/players/photos.py). Older apps ignore it.
            "photoUrl": photos.photo_url(user["id"]),
        },
        "settings": p["settings"],
        # The app shows onboarding until these are filled in.
        # Positions are optional for every goal since Stage 2 (UX spec v1.1 §4):
        # a goal is enough. Older accounts with positions but no goal still count.
        "profileComplete": bool(p["display_name"] and p["birth_date"] and (p["positions"] or d["goal"])),
        # Under 18: the guardian approves the account (guardian.py). The old consent tick
        # still counts while texts are a placeholder and can't reach guardians.
        "needsGuardian": not guardian.allowed(user["id"], "account", age, p["guardian_consent"]),
        "guardianStatus": guardian.status(user["id"]) if age is not None and age < 18 else None,
        # Under-18 sign-up (D1): may this account be under 18, and does the
        # "already said yes" tick count (testers only, texts off)? Added fields.
        "under18Signup": guardian.under18_signup_allowed(user["id"]),
        "selfConfirm": guardian.self_confirm_counts(user["id"]),
        # Stage 4: what this player may do right now (adults: everything; under
        # 18: the guardian's answers), so the app offers only allowed actions.
        # The server still checks each action itself. Added field.
        "permissions": {
            **guardian.permissions(user["id"], age, p["guardian_consent"]),
            "post": pitchside.can_post(user["id"]),
        },
    }


@router.get("/me")
def me(user: dict = Depends(auth.current_user)) -> dict:
    return _me(user)


@router.patch("/me")
def update_me(body: ProfileIn, user: dict = Depends(auth.current_user)) -> dict:
    values = body.model_dump(exclude_unset=True, exclude={"settings"})
    # Under-18 sign-up is paused until guardians can really be reached (UX spec
    # v1.1, D1). The rule bites when a date of birth makes the player under 18.
    # Stage 7f: a date of birth is set once. Changing it later would let a
    # player step around the under-18 rules (guardian approval, no games
    # without a yes), so the app shows it locked and the server enforces it.
    # Sending the same date again is fine (an old app saving every field).
    if "birth_date" in values:
        saved = store.get_profile(user["id"])["birth_date"]
        if saved is not None and values["birth_date"] != saved:
            raise HTTPException(409, BIRTH_DATE_LOCKED)
    if values.get("birth_date") is not None:
        age = store.age_on(values["birth_date"])
        if age is not None and age < 18 and not guardian.under18_signup_allowed(user["id"]):
            raise HTTPException(403, UNDER18_PAUSED)
    if "positions" in values:
        bad = [p for p in values["positions"] or [] if p not in POSITIONS]
        if bad:
            raise HTTPException(422, f"Unknown position: {', '.join(bad)}")
    if values.get("region") and values["region"] not in GHANA_REGIONS:
        raise HTTPException(422, "Pick a region from the list.")
    if values.get("guardian_email") and not EMAIL.match(values["guardian_email"]):
        raise HTTPException(422, "The guardian's email doesn't look right.")
    # Two-footed means the weaker foot is as good as the other: always 5.
    if values.get("foot") == "both":
        values["weak_foot"] = 5
    extra = {k: values.pop(k) for k in list(values) if k in details.FIELDS}
    if extra:
        details.save(user["id"], extra)
    if body.settings is not None:
        current = store.get_profile(user["id"])["settings"]
        changes = {
            to_camel(k): v for k, v in body.settings.model_dump(mode="json", exclude_unset=True).items()
        }
        # Picking a number of sessions is asking for a plan (0 is turning it off).
        if "sessionsPerWeek" in changes and "planOptIn" not in changes:
            changes["planOptIn"] = changes["sessionsPerWeek"] > 0
        if "homeLayouts" in changes:  # one goal at a time: keep the other goals' layouts
            changes["homeLayouts"] = {**(current.get("homeLayouts") or {}), **(changes["homeLayouts"] or {})}
        if "notifications" in changes:  # one switch at a time: keep the others
            changes["notifications"] = {
                **(current.get("notifications") or {}),
                **(changes["notifications"] or {}),
            }
        values["settings"] = {**current, **changes}
    store.update_profile(user["id"], values)
    return _me(user)


def delete_account(uid: str, by: str = "player") -> None:
    """Delete the account, every row that points at it, and its files in storage."""
    keys = store.delete_user(uid)
    for key in keys:
        try:
            storage().delete(key)
        except Exception as exc:  # keep going: the account is already gone
            log.warning("delete.storage_failed", key=key, error=str(exc))
    log.info("player.deleted", user_id=uid, files=len(keys), by=by)


@router.delete("/me", status_code=204)
def delete_me(user: dict = Depends(auth.current_user)) -> None:
    p = store.get_profile(user["id"])
    if guardian.needs_guardian_to_delete(user["id"], store.age_on(p["birth_date"])):
        raise HTTPException(409, "Your guardian needs to agree first. Ask them from Settings › Your data.")
    delete_account(user["id"])


@router.get("/meta")
def meta() -> dict:
    return {
        "positions": POSITIONS,
        "regions": GHANA_REGIONS,
        "drills": drill_catalogue(),
        # Guardian texts are a placeholder until an SMS provider is chosen (sms.py). While they
        # can't reach phones, the app shows the interim "they've already said yes" tick.
        "textsLive": sms.live(),
        # Stage 7: the goals new players are offered, in order. Unknown ids are
        # dropped so a typo in the setting can't offer a goal the server refuses.
        # Old apps ignore this; new apps that don't see it offer the first six.
        "offeredGoals": [g for g in settings().offered_goals if g in details.GOALS],
        # Kept for installed apps. Accounts get the real answer in GET /v1/me
        # ("selfConfirm"), since the tick now counts for testers only (D1).
        "guardianSelfConfirm": settings().guardian_self_confirm
        and not sms.live()
        and settings().under18_signup == "testing",
    }


# ---------------------------------------------------------------- videos


class UploadMeta(Body):
    title: str = Field("", max_length=120)
    clip_type: Literal["match", "training", "drill", "highlight"] = "match"
    drill: str | None = None
    target: Point | None = None
    target_at_seconds: float = 0.0
    calibration: Calibration | None = None
    # The app's own id for this upload (its upload queue). Sending the same one again
    # (a retry after the connection dropped) returns the clip already made: no duplicates.
    client_id: str | None = Field(None, max_length=40)
    # A Pitchside challenge attempt (pep/data/challenges.json). Weekly ones are Tracka drills.
    challenge: str | None = Field(None, max_length=40)
    # Let Pep watch it? False keeps the clip on your profile only, with no
    # analysis (you can ask later: POST /videos/{id}/review). Tests and
    # challenges are always watched: Pep counts them. Default True, so apps
    # from before this field behave as they did.
    review: bool = True
    # Stage 7b: choices made on the upload screen, carried out once the clip
    # arrives (the app's upload queue may send it much later). Posting still
    # needs the guardian's yes; a caption with contact details is refused.
    post: bool = False
    caption: str = Field("", max_length=300)
    portfolio: bool = False


def _video_view(v: dict, base: str, full: bool = False, kit: list[str] | None = None) -> dict:
    """base: this API's own address. Local-disk storage gives links like /files/...,
    which only work from another website (the app) once they're absolute."""

    def link(key: str) -> str:
        u = storage().url(key)
        return base.rstrip("/") + u if u.startswith("/") else u

    r = v.get("result") or {}
    view = {
        "id": v["id"],
        "title": v.get("title") or "",
        "clipType": v["clip_type"],
        "drill": v.get("drill"),
        "createdAt": v["created_at"].isoformat(),
        "status": store.video_status(v),
        "overallScore": r.get("overallScore"),
        "confidence": r.get("confidence"),
        "thumbnailUrl": link(v["thumb_key"]) if v.get("thumb_key") else None,
    }
    rv = review.review(r if v.get("status") == "READY" else None, kit)
    if rv is not None:
        view["reviewNote"] = rv["note"]  # the line under it in Pep › Reviews
    if full:
        view |= {
            "videoUrl": link(v["video_key"]),
            "overlayUrl": link(v["overlay_key"]) if v.get("overlay_key") else None,
            "error": r.get("error") or v.get("error"),
            "analysis": r if v.get("status") == "READY" else None,
            # Pep's review as a story: headline, moments, tips with drills (pep/players/review.py)
            "review": rv,
            # A Pitchside challenge try: the app opens "Pep counted it" for it.
            "challengeId": pitchside.challenge_of(v["id"]),
        }
    return view


@router.get("/videos")
def my_videos(
    req: Request, background: BackgroundTasks, user: dict = Depends(auth.current_user)
) -> list[dict]:
    # postId: the clip's Pitchside post, if it's posted (so the clip menu can take it down).
    on_feed = pitchside.posted(user["id"])
    rows = store.list_videos(user["id"])
    # Older clips saved without Pep have no cover yet: make a few, after this reply.
    from . import thumbs

    background.add_task(thumbs.backfill, rows)
    saved = store.saved_review_ids(user["id"])
    return [
        _video_view(v, str(req.base_url)) | {"postId": on_feed.get(v["id"]), "reviewSaved": v["id"] in saved}
        for v in rows
    ]


@router.put("/videos/{video_id}/review-saved", status_code=204)
def save_review(video_id: str, user: dict = Depends(auth.current_user)) -> None:
    """Stage 7f: keep this review under Saved (a bookmark on Pep's feedback)."""
    if store.get_video(user["id"], video_id) is None:
        raise HTTPException(404, "Video not found.")
    store.save_review(user["id"], video_id, True)


@router.delete("/videos/{video_id}/review-saved", status_code=204)
def unsave_review(video_id: str, user: dict = Depends(auth.current_user)) -> None:
    if store.get_video(user["id"], video_id) is None:
        raise HTTPException(404, "Video not found.")
    store.save_review(user["id"], video_id, False)


@router.post("/videos", status_code=202)
async def upload(
    background: BackgroundTasks,
    video: UploadFile = File(...),
    meta: str = Form("{}"),
    user: dict = Depends(auth.current_user),
) -> dict:
    """Store the clip, queue it for Pep, and answer at once. The app polls GET /videos/{id}."""
    me_ = _me(user)
    # Casual and Explore players can ask Pep about one video without picking a
    # position (UX spec v1.1 §7: one-off feedback, no goal or plan needed). The
    # pipeline already handles "no position": it scores without a role.
    casual = me_["profile"].get("goal") in details.POSITION_OPTIONAL_GOALS
    if not me_["profileComplete"] or (not me_["profile"]["positions"] and not casual):
        raise HTTPException(
            409, "Finish your profile first: Pep needs your age and positions to score you fairly."
        )
    if me_["needsGuardian"]:
        raise HTTPException(403, "Players under 18 need a parent or guardian's consent before uploading.")
    try:
        m = UploadMeta.model_validate(json.loads(meta or "{}"))
    except ValueError as exc:
        raise HTTPException(422, f"Bad clip details: {exc}") from None
    if m.challenge:
        found = pitchside.challenge(m.challenge)
        if found is None:
            raise HTTPException(422, "Unknown challenge.")
        kind, ch = found
        if kind == "weekly":
            m.clip_type, m.drill = "drill", ch["drill"]
        elif m.clip_type == "drill":
            m.clip_type = "highlight"
    if m.clip_type == "drill" and m.drill not in drill_catalogue():
        raise HTTPException(422, "Pick which drill this is.")

    if m.client_id:
        done = store.video_for_client_id(user["id"], m.client_id)
        if done is not None:
            return {"id": done, "status": "QUEUED", "duplicate": True}

    video_id = str(uuid.uuid4())
    suffix = Path(video.filename or "clip.mp4").suffix.lower() or ".mp4"
    key = f"players/{user['id']}/videos/{video_id}{suffix}"
    with tempfile.NamedTemporaryFile(suffix=suffix) as tmp:
        size = 0
        while chunk := await video.read(1 << 20):
            size += len(chunk)
            if size > MAX_UPLOAD_BYTES:
                raise HTTPException(413, "This clip is over 300 MB. Trim it or record at 720p.")
            tmp.write(chunk)
        tmp.flush()
        if size == 0:
            raise HTTPException(422, "The file is empty.")
        _check_length(Path(tmp.name))
        try:
            save(key, Path(tmp.name), video.content_type or "video/mp4")
        except StorageDown:
            raise HTTPException(
                503,
                "We couldn't save your clip right now. It's still on your phone: try again in a few minutes.",
            ) from None
        watch = m.review or m.clip_type == "drill" or bool(m.challenge)
        # No Pep, no cover from Pep: take one ourselves (pep/players/thumbs.py).
        if not watch:
            from . import thumbs

            thumbs.make(Path(tmp.name), video_id)

    watch = m.review or m.clip_type == "drill" or bool(m.challenge)
    job_id = None
    if watch:
        job_id = _queue_review(me_, video_id, key, m)
    store.add_video(
        user["id"],
        video_id,
        m.title or "",
        key,
        m.clip_type,
        m.drill if m.clip_type == "drill" else None,
        size,
        job_id,
    )
    if m.client_id:
        store.remember_client_id(user["id"], m.client_id, video_id)
    if m.challenge:
        pitchside.record_attempt(user["id"], video_id, m.challenge)
    if m.portfolio:
        from . import card

        card.set_clips(user["id"], [*card.clips(user["id"]), video_id])
    if m.post and pitchside.can_post(user["id"]) and not pitchside.has_contact_details(m.caption):
        pitchside.add_post(user["id"], video_id, m.caption)
    if not watch:
        log.info("player.upload", user_id=user["id"], video_id=video_id, bytes=size, review=False)
        return {"id": video_id, "status": "SAVED"}

    from ..api.app import kick_workers

    background.add_task(kick_workers)
    log.info("player.upload", user_id=user["id"], video_id=video_id, bytes=size)
    return {"id": video_id, "status": "QUEUED"}


def _seconds(path: Path) -> float | None:
    """A clip's length in seconds: ffprobe (in the API image), else OpenCV, else None."""
    import shutil
    import subprocess

    if shutil.which("ffprobe"):
        r = subprocess.run(
            ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)],
            capture_output=True,
            text=True,
            timeout=20,
            check=False,
        )
        try:
            return float(r.stdout.strip())
        except ValueError:
            return None
    try:
        from ..video.frames import probe

        return probe(path).duration
    except Exception:  # noqa: BLE001 - unreadable here is the pipeline's to report
        return None


def _check_length(path: Path) -> None:
    """Refuse a clip longer than settings.max_clip_seconds (Stage 6 safety item).

    Concept: SERVER-SIDE VALIDATION. The app's picker limits clips to three
    minutes, but any client can be changed or bypassed, so the API checks the
    real file too. A small grace (2 s) allows for rounding in phone headers.
    A file OpenCV can't read is left to the pipeline, which already reports
    "can't be read as a video" on the clip itself.
    """
    seconds = _seconds(path)
    if seconds is None:
        return
    from ..config import settings

    limit = settings().max_clip_seconds
    if seconds > limit + 2:
        minutes = int(limit // 60)
        raise HTTPException(
            413,
            f"This clip is {int(seconds // 60)}:{int(seconds % 60):02d} long. Trim it to {minutes} minutes or less.",
        )


def _queue_review(me_: dict, video_id: str, key: str, m: UploadMeta) -> str:
    """Put a clip in Pep's queue (the jobs table) and return the job's id."""
    p = me_["profile"]
    request = AnalysisRequest(
        analysis_id=video_id,
        video_url=key,
        positions=p["positions"],
        clip_type=m.clip_type,
        drill=m.drill if m.clip_type == "drill" else None,
        player_height_m=p["heightM"],
        age_years=p["age"],
        sex=p["sex"],
        target=m.target,
        target_at_seconds=m.target_at_seconds,
        calibration=m.calibration,
        player_label=p["displayName"],
        coach_notes=bool(me_["settings"].get("coachNotes", True)),
    )
    return str(db.enqueue(request.to_wire(), source="app", video_key=key)["id"])


@router.post("/videos/{video_id}/review", status_code=202)
def ask_pep(video_id: str, background: BackgroundTasks, user: dict = Depends(auth.current_user)) -> dict:
    """Ask Pep to watch a clip you saved without a review. Once only."""
    v = store.get_video(user["id"], video_id)
    if v is None:
        raise HTTPException(404, "Video not found.")
    # Already with Pep (or done): nothing to do. A failed read can be tried
    # again: it gets a fresh job (the old one stays, for the record).
    if v.get("job_id") and v.get("status") != "FAILED":
        return {"id": video_id, "status": v.get("status") or "QUEUED"}
    m = UploadMeta(clip_type=v["clip_type"], drill=v.get("drill"))
    store.set_video_job(user["id"], video_id, _queue_review(_me(user), video_id, v["video_key"], m))
    from ..api.app import kick_workers

    background.add_task(kick_workers)
    return {"id": video_id, "status": "QUEUED"}


@router.get("/videos/{video_id}")
def one_video(video_id: str, req: Request, user: dict = Depends(auth.current_user)) -> dict:
    v = store.get_video(user["id"], video_id)
    if v is None:
        raise HTTPException(404, "Video not found.")
    kit = store.get_profile(user["id"])["settings"].get("kit")
    return _video_view(v, str(req.base_url), full=True, kit=kit) | {
        "reviewSaved": video_id in store.saved_review_ids(user["id"])
    }


class RenameIn(Body):
    title: str = Field(max_length=120)


@router.patch("/videos/{video_id}")
def rename(video_id: str, body: RenameIn, req: Request, user: dict = Depends(auth.current_user)) -> dict:
    if not store.rename_video(user["id"], video_id, body.title.strip()):
        raise HTTPException(404, "Video not found.")
    return one_video(video_id, req, user)


@router.delete("/videos/{video_id}", status_code=204)
def remove(video_id: str, user: dict = Depends(auth.current_user)) -> None:
    keys = store.delete_video(user["id"], video_id)
    if not keys:
        raise HTTPException(404, "Video not found.")
    for key in keys:
        try:
            storage().delete(key)
        except Exception as exc:
            log.warning("delete.storage_failed", key=key, error=str(exc))


# ---------------------------------------------------------------- coach + opportunities


@router.get("/coach")
def coach(user: dict = Depends(auth.current_user)) -> dict:
    """
    The coach summary (Home and Pep) plus `skillAreas` (Me › Growth): bands, measured
    averages, confidence and trends compared with the player's age group. The old
    `overallScore` stays for installed apps; the new design doesn't show it.
    """
    videos = store.list_videos(user["id"])
    p = store.get_profile(user["id"])
    out = summary(videos, p["positions"])
    out["skillAreas"] = public_bands(
        skill_areas(videos, p["positions"], store.age_on(p["birth_date"]), p["sex"])
    )
    return out


@router.get("/tips")
def tips(req: Request, user: dict = Depends(auth.current_user)) -> list[dict]:
    """
    Pep › Tips: every tip from the player's ready clips, newest first. Each one says
    which clip and moment it came from (so the app can jump there) and the drill
    Pep picked for the player's kit. Only the logged-in player's own clips.
    """
    videos = store.list_videos(user["id"])
    kit = store.get_profile(user["id"])["settings"].get("kit")
    thumbs = {v["id"]: _video_view(v, str(req.base_url))["thumbnailUrl"] for v in videos}
    return [t | {"thumbnailUrl": thumbs.get(t["videoId"])} for t in review.all_tips(videos, kit)]


@router.get("/opportunities")
def opportunities(user: dict = Depends(auth.current_user)) -> dict:
    """Trials, academies and tournaments will appear here. Not built yet: the app shows 'coming soon'."""
    return {"comingSoon": True, "items": []}


# ---------------------------------------------------------------- training (week, sessions, events, health)
from .training_routes import router as training_router  # noqa: E402  (after this router exists)

router.include_router(training_router)

from .guardian_routes import router as guardian_router  # noqa: E402

router.include_router(guardian_router)

from .card import router as card_router  # noqa: E402

router.include_router(card_router)
router.include_router(pitchside.router)

# Games at pitches, and who's interested (a count): pep/players/games.py
from .games import router as games_router  # noqa: E402

router.include_router(games_router)

from .notifications import router as notifications_router  # noqa: E402

router.include_router(notifications_router)

from .progress import router as progress_router  # noqa: E402

router.include_router(progress_router)

from .account import router as account_router  # noqa: E402

router.include_router(account_router)

# Crash reports from the app (POST /v1/app-errors): pep/players/app_errors.py
from .app_errors import router as app_errors_router  # noqa: E402

router.include_router(app_errors_router)

# Your profile photo (PUT/DELETE /v1/me/photo): pep/players/photos.py
router.include_router(photos.router)

# Sign in with Google (POST /v1/auth/google): pep/players/google_auth.py
from .google_auth import router as google_router  # noqa: E402

router.include_router(google_router)
