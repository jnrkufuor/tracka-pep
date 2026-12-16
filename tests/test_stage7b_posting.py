"""
Stage 7b: a clip saved without Pep can go on Pitchside and in the portfolio,
and the upload screen's choices (post, portfolio) are carried out on arrival.
"""

from __future__ import annotations

import json

from fastapi.testclient import TestClient
from test_player_api import complete_profile, headers, signup

from pep.api.app import app


def _adult(client, email):
    h = signup(client, email)
    complete_profile(client, h, birth="2000-03-01", consent=True)
    return h


def _send(client, h, video, **meta):
    with video.open("rb") as f:
        r = client.post(
            "/v1/videos",
            files={"video": ("clip.mp4", f, "video/mp4")},
            data={"meta": json.dumps({"title": "Kickabout", "clipType": "match", **meta})},
            headers=headers(h),
        )
    assert r.status_code == 202, r.text
    return r.json()


def test_a_clip_saved_without_pep_can_be_posted(blank_video):
    with TestClient(app) as client:
        h = _adult(client, "saved@example.com")
        v = _send(client, h, blank_video, review=False)
        assert v["status"] == "SAVED"
        r = client.post("/v1/posts", json={"videoId": v["id"]}, headers=headers(h))
        assert r.status_code == 201, r.text


def test_upload_choices_post_and_add_to_portfolio(blank_video):
    with TestClient(app) as client:
        h = _adult(client, "both@example.com")
        v = _send(
            client, h, blank_video, review=False, post=True, portfolio=True, caption="Sunday on the street"
        )
        mine = client.get("/v1/videos", headers=headers(h)).json()
        assert mine[0]["postId"]
        assert v["id"] in client.get("/v1/card", headers=headers(h)).json()["portfolio"]


def test_upload_post_still_needs_the_guardian(blank_video):
    with TestClient(app) as client:
        kid = signup(client, "kid7b@example.com")
        complete_profile(client, kid, birth="2011-05-05", consent=True)
        _send(client, kid, blank_video, review=False, post=True)
        assert client.get("/v1/videos", headers=headers(kid)).json()[0].get("postId") is None


def test_upload_post_refuses_contact_details(blank_video):
    with TestClient(app) as client:
        h = _adult(client, "contact@example.com")
        _send(client, h, blank_video, review=False, post=True, caption="call me 0244123456")
        assert client.get("/v1/videos", headers=headers(h)).json()[0].get("postId") is None
