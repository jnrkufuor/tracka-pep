"""
Cover pictures for clips Pep didn't watch (Stage 7b).

WHY: a clip's cover used to come only from Pep's analysis job, so a clip
saved without Pep had no picture anywhere: Videos, the portfolio, Pitchside.
Now the API takes one frame itself when such a clip arrives.

HOW: ffmpeg grabs a frame one second in (or the first frame of a very short
clip), scaled to 480 px wide, and stores it beside the video. The key lives
in its own small table pointing at the video, so the videos table is left
unchanged. Best effort: no ffmpeg, or a frame that won't decode, simply
means no cover, exactly as before (handbook 09).
"""

from __future__ import annotations

import shutil
import subprocess
import tempfile
from pathlib import Path

from sqlalchemy import Column, ForeignKey, String, Table, insert, select

from .. import db
from ..log import get_logger
from ..storage import storage

log = get_logger(__name__)

video_thumbs = Table(
    "video_thumbs",
    db.metadata,
    Column("video_id", String(64), ForeignKey("videos.id"), primary_key=True),
    Column("thumb_key", String(255), nullable=False),
)


def make(video: Path, video_id: str) -> str | None:
    """Take a cover frame from [video] and store it. Returns its key, or None."""
    if shutil.which("ffmpeg") is None:
        return None
    with tempfile.TemporaryDirectory(prefix="thumb-") as tmp:
        out = Path(tmp) / "thumb.jpg"
        for at in ("1", "0"):
            r = subprocess.run(
                [
                    "ffmpeg",
                    "-y",
                    "-loglevel",
                    "error",
                    "-ss",
                    at,
                    "-i",
                    str(video),
                    "-frames:v",
                    "1",
                    "-vf",
                    "scale=480:-2",
                    str(out),
                ],
                capture_output=True,
                timeout=20,
                check=False,
            )
            if r.returncode == 0 and out.exists() and out.stat().st_size > 0:
                break
        else:
            log.info("thumb.none", video_id=video_id)
            return None
        key = f"thumbs/v-{video_id}.jpg"
        try:
            storage().put(key, out, "image/jpeg")
        except Exception as exc:  # storage down: no cover, the clip is fine
            log.warning("thumb.store_failed", video_id=video_id, error=str(exc))
            return None
    with db.engine().begin() as c:
        c.execute(insert(video_thumbs).values(video_id=video_id, thumb_key=key))
    return key


def keys(video_ids: list[str]) -> dict[str, str]:
    """Covers made by the API for these videos, by video id."""
    if not video_ids:
        return {}
    with db.engine().connect() as c:
        return {
            r.video_id: r.thumb_key
            for r in c.execute(select(video_thumbs).where(video_thumbs.c.video_id.in_(video_ids)))
        }


def backfill(rows: list[dict], limit: int = 3) -> None:
    """
    Make covers for a few older clips that have none (saved without Pep
    before covers existed, Stage 7c). Runs after the list is sent, a few at a
    time, so the list never waits; the next visit shows them.
    """
    todo = [r for r in rows if not r.get("thumb_key") and not r.get("job_id") and r.get("video_key")][:limit]
    for r in todo:
        try:
            with tempfile.TemporaryDirectory(prefix="backfill-") as tmp:
                src = storage().fetch(r["video_key"], Path(tmp) / "clip")
                make(src, r["id"])
        except Exception as exc:  # a missing file or storage down: try next time
            log.info("thumb.backfill_failed", video_id=r["id"], error=str(exc))
