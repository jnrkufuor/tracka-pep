"""Stage 6 safety items: link-code guessing is limited; long clips are refused."""

from __future__ import annotations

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
    routes._check_length(tmp_path / "x.mp4")  # no error
