"""Stage 6 safety items: link-code guessing is limited; long clips are refused."""

from __future__ import annotations

from datetime import UTC
from pathlib import Path

import pytest
from fastapi import HTTPException

from pep.players import guardian_routes as gr
from pep.players import routes


class _Req:
    def __init__(self, ip: str) -> None:
        self.headers = {"x-forwarded-for": ip}
        self.client = None


def test_wrong_link_codes_are_limited_per_caller(monkeypatch):
    gr._misses.clear()
    monkeypatch.setattr(gr.guardian, "by_code", lambda code: None)
    for _ in range(gr.LOOKUP_MISSES):
        with pytest.raises(HTTPException) as e:
            gr._find("ZZZZ", _Req("10.0.0.1"))
        assert e.value.status_code == 404
    with pytest.raises(HTTPException) as e:
        gr._find("ZZZZ", _Req("10.0.0.1"))
    assert e.value.status_code == 429
    # Someone else is not affected.
    with pytest.raises(HTTPException) as e:
        gr._find("ZZZZ", _Req("10.0.0.2"))
    assert e.value.status_code == 404
    gr._misses.clear()


def test_a_real_link_is_never_counted(monkeypatch):
    gr._misses.clear()
    monkeypatch.setattr(gr.guardian, "by_code", lambda code: {"user_id": "u"})
    for _ in range(gr.LOOKUP_MISSES * 3):
        assert gr._find("ABCD", _Req("10.0.0.3")) == {"user_id": "u"}
    gr._misses.clear()


def test_clips_over_the_limit_are_refused(monkeypatch, tmp_path: Path):
    from pep.video import frames

    class Info:
        duration = 200.0

    monkeypatch.setattr(frames, "probe", lambda p: Info())
    monkeypatch.setattr("shutil.which", lambda name: None)  # no ffprobe: OpenCV path
    with pytest.raises(HTTPException) as e:
        routes._check_length(tmp_path / "x.mp4")
    assert e.value.status_code == 413
    Info.duration = 181.0  # within the grace
    routes._check_length(tmp_path / "x.mp4")


def test_unreadable_files_are_left_to_the_pipeline(monkeypatch, tmp_path: Path):
    from pep.video import frames

    def boom(p):
        raise ValueError("nope")

    monkeypatch.setattr(frames, "probe", boom)
    monkeypatch.setattr("shutil.which", lambda name: None)
    routes._check_length(tmp_path / "x.mp4")  # no error


@pytest.mark.skipif(__import__("shutil").which("ffmpeg") is None, reason="needs ffmpeg")
def test_covers_and_length_with_real_ffmpeg(tmp_path: Path):
    """The API image has ffmpeg (Dockerfile): a saved clip gets a cover and a length."""
    import subprocess

    clip = tmp_path / "c.mp4"
    subprocess.run(
        ["ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc=size=320x240:rate=10", "-t", "3", str(clip)],
        check=True,
    )
    assert 2.5 < routes._seconds(clip) < 3.5


def test_feed_author_photo_only_for_adults(monkeypatch):
    from pep.players import pitchside

    monkeypatch.setattr(pitchside, "_photo", lambda uid: "/files/p.jpg")

    def fake(age):
        monkeypatch.setattr(
            pitchside.store,
            "get_profile",
            lambda uid: {"positions": ["LW"], "region": "Central", "display_name": "Jay K"},
        )
        monkeypatch.setattr(pitchside.details, "get", lambda uid: {})
        monkeypatch.setattr(pitchside, "_age", lambda p: age)
        monkeypatch.setattr(pitchside.card, "shirt_name", lambda p, d: "J. KUFUOR")
        return pitchside.author("u")

    assert fake(21)["photoUrl"] == "/files/p.jpg"
    assert fake(16)["photoUrl"] is None
    assert fake(None)["photoUrl"] is None


def test_a_review_can_be_saved_and_unsaved():
    """Stage 7f: Pep > Video feedback > Saved. Only your own videos."""
    import uuid
    from datetime import datetime

    from fastapi.testclient import TestClient
    from sqlalchemy import insert
    from test_player_api import headers, signup

    from pep import db
    from pep.api.app import app
    from pep.players import store

    with TestClient(app) as client:
        h = signup(client)
        uid = client.get("/v1/me", headers=headers(h)).json()["id"]
        vid = str(uuid.uuid4())
        with db.engine().begin() as c:
            c.execute(
                insert(store.videos).values(
                    id=vid,
                    user_id=uid,
                    title="",
                    video_key="k",
                    clip_type="match",
                    created_at=datetime.now(UTC),
                )
            )
        assert client.put(f"/v1/videos/{vid}/review-saved", headers=headers(h)).status_code == 204
        assert client.get("/v1/videos", headers=headers(h)).json()[0]["reviewSaved"] is True
        assert client.delete(f"/v1/videos/{vid}/review-saved", headers=headers(h)).status_code == 204
        assert client.get("/v1/videos", headers=headers(h)).json()[0]["reviewSaved"] is False
        assert client.put("/v1/videos/nope/review-saved", headers=headers(h)).status_code == 404
