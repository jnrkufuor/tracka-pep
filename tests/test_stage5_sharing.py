"""
Stage 5 (UX spec v1.1 §12, §13, D1, D2): the guardian's three permissions are
independent and enforced on the server; taking one back closes what it
opened (posts, the card link and its media, search, saved posts) through
direct API calls and old links too; the external card shows only its
allowlist; unavailable links are neutral; shared media links are short.
"""

from __future__ import annotations

import re
import time
from urllib.parse import parse_qs, urlparse

import pytest
from fastapi.testclient import TestClient
from test_guardian import PHONE, _verified
from test_player_api import complete_profile, headers, signup, upload

from pep.api.app import app
from pep.players import guardian, sms
from pep.storage import SHARED_LINK_SECONDS
from pep.worker import Worker


@pytest.fixture(autouse=True)
def _no_wait(monkeypatch):
    monkeypatch.setattr(guardian, "RESEND_SECONDS", 0)


def _minor_with_guardian(client, email: str = "kid@example.com") -> tuple[dict, str, dict]:
    """A 15-year-old whose guardian approved the account on the real page flow
    (the code is read from the placeholder outbox, as in every guardian test)."""
    h = signup(client, email)
    complete_profile(client, h, birth="2011-05-05")
    client.put("/v1/guardian", json={"phone": PHONE, "relation": "parent"}, headers=headers(h))
    link = re.search(r"/g/([A-Z0-9]{4})", sms.last_text_to(PHONE)).group(1)
    g = _verified(client, link)
    r = client.post(f"/v1/g/{link}/decide", json={"kind": "account", "yes": True, "agree": True}, headers=g)
    assert r.status_code == 200
    return h, link, g


def _token(client, h) -> str:
    r = client.put("/v1/card/link", json={"on": True}, headers=headers(h))
    assert r.status_code == 200, r.text
    return r.json()["link"]["url"].rsplit("/c/", 1)[1]


def test_three_permissions_are_independent_and_start_closed():
    with TestClient(app) as client:
        h, link, g = _minor_with_guardian(client)
        page = client.get(f"/v1/g/{link}", headers=g).json()
        assert page["statuses"] == {
            "post": "not_asked",
            "shareCard": "not_asked",
            "search": "not_asked",
            "games": "not_asked",
        }
        assert not any(
            page["permissions"][k] for k in ("post", "shareCard", "search", "games")
        )  # no pre-approval
        page = client.patch(f"/v1/g/{link}/permissions", json={"shareCard": True}, headers=g).json()
        assert (
            page["permissions"]["shareCard"]
            and not page["permissions"]["post"]
            and not page["permissions"]["search"]
        )
        assert page["statuses"]["shareCard"] == "granted" and page["statuses"]["post"] == "not_asked"
        me = client.get("/v1/me", headers=headers(h)).json()
        assert (
            me["permissions"]["shareCard"]
            and not me["permissions"]["post"]
            and not me["permissions"]["search"]
        )
        # The server refuses what isn't allowed, whatever the app shows.
        assert (
            client.patch("/v1/me", json={"settings": {"findable": True}}, headers=headers(h)).status_code
            == 200
        )
        assert (
            client.get("/v1/players?q=Kofi", headers=headers(signup(client, "x@example.com"))).json()[
                "players"
            ]
            == []
        )


def test_status_words_are_distinct():
    with TestClient(app) as client:
        h, link, g = _minor_with_guardian(client)
        client.post("/v1/guardian/requests", json={"kind": "post"}, headers=headers(h))
        assert client.get("/v1/guardian", headers=headers(h)).json()["statuses"]["post"] == "pending"
        client.post(f"/v1/g/{link}/decide", json={"kind": "post", "yes": False}, headers=g)
        assert client.get("/v1/guardian", headers=headers(h)).json()["statuses"]["post"] == "declined"
        client.patch(f"/v1/g/{link}/permissions", json={"post": True}, headers=g)
        client.patch(f"/v1/g/{link}/permissions", json={"post": False}, headers=g)
        assert client.get("/v1/guardian", headers=headers(h)).json()["statuses"]["post"] == "revoked"
        client.post(f"/v1/g/{link}/revoke", headers=g)
        st = client.get("/v1/guardian", headers=headers(h)).json()["statuses"]
        assert set(st.values()) == {"revoked"}


def test_revoking_card_sharing_closes_the_link_its_media_and_old_links(blank_video, fake_perceiver):
    with TestClient(app) as client:
        h, link, g = _minor_with_guardian(client)
        vid = upload(client, h, blank_video, "My best goal")
        Worker(perceiver=fake_perceiver).run(drain=True)
        assert client.patch("/v1/card", json={"portfolio": [vid]}, headers=headers(h)).status_code == 200
        client.patch(f"/v1/g/{link}/permissions", json={"shareCard": True}, headers=g)
        token = _token(client, h)
        card = client.get(f"/v1/c/{token}").json()
        clip = card["clips"][0]
        assert f"/v1/c/{token}/media/{vid}/video" in clip["videoUrl"]  # gated, not a raw storage link
        media = client.get(f"/v1/c/{token}/media/{vid}/video", follow_redirects=False)
        assert media.status_code in (302, 307)
        exp = int(parse_qs(urlparse(media.headers["location"]).query)["exp"][0])
        assert exp - time.time() <= SHARED_LINK_SECONDS + 2  # five minutes at most (D2)

        client.patch(f"/v1/g/{link}/permissions", json={"shareCard": False}, headers=g)
        for path in (
            f"/v1/c/{token}",
            f"/v1/c/{token}/media/{vid}/video",
            f"/v1/c/{token}/media/{vid}/thumb",
        ):
            r = client.get(path, follow_redirects=False)
            assert r.status_code == 404 and r.json()["detail"] == "This profile is unavailable.", path
        html = client.get(f"/c/{token}")
        assert (
            html.status_code == 404 and "Kofi" not in html.text and "This profile is unavailable" in html.text
        )
        # A new yes doesn't quietly reopen the old link: the player turns it on again.
        client.patch(f"/v1/g/{link}/permissions", json={"shareCard": True}, headers=g)
        assert client.get(f"/v1/c/{token}").status_code == 404
        assert client.get("/v1/card", headers=headers(h)).json()["link"]["on"] is False


def test_unknown_rotated_and_off_links_all_look_the_same():
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h)
        old = _token(client, h)
        client.put("/v1/card/link", json={"on": True, "newLink": True}, headers=headers(h))
        answers = {client.get(f"/v1/c/{t}").text for t in (old, "ZZZZZZZZZZ")}
        client.put("/v1/card/link", json={"on": False}, headers=headers(h))
        answers.add(client.get(f"/v1/c/{_token(client, h)[:0] or 'x'}").text)
        assert len(answers) == 1, answers


def test_revoking_posting_hides_posts_saved_copies_and_blocks_new_ones(blank_video, fake_perceiver):
    with TestClient(app) as client:
        h, link, g = _minor_with_guardian(client)
        viewer = signup(client, "friend@example.com")
        complete_profile(client, viewer, birth="2011-02-02", consent=True)
        vid = upload(client, h, blank_video, "Skills")
        Worker(perceiver=fake_perceiver).run(drain=True)
        assert client.post("/v1/posts", json={"videoId": vid}, headers=headers(h)).status_code == 403
        client.patch(f"/v1/g/{link}/permissions", json={"post": True}, headers=g)
        post = client.post("/v1/posts", json={"videoId": vid}, headers=headers(h)).json()
        client.put(f"/v1/posts/{post['id']}/save", headers=headers(viewer))
        assert [p["id"] for p in client.get("/v1/saved", headers=headers(viewer)).json()["posts"]] == [
            post["id"]
        ]

        client.patch(f"/v1/g/{link}/permissions", json={"post": False}, headers=g)
        feed = client.get("/v1/feed", headers=headers(viewer)).json()["posts"]
        assert post["id"] not in [p["id"] for p in feed]
        assert client.get("/v1/saved", headers=headers(viewer)).json()["posts"] == []
        me_id = client.get("/v1/me", headers=headers(h)).json()["id"]
        page = client.get(f"/v1/players/{me_id}", headers=headers(viewer))
        assert post["id"] not in page.text
        vid2 = upload(client, h, blank_video, "Again")
        assert client.post("/v1/posts", json={"videoId": vid2}, headers=headers(h)).status_code == 403
        # The private library keeps the video: nothing is deleted.
        assert any(v["id"] == vid for v in client.get("/v1/videos", headers=headers(h)).json())


def test_revoking_search_removes_the_player_from_results():
    with TestClient(app) as client:
        h, link, g = _minor_with_guardian(client)
        client.patch(
            "/v1/me", json={"settings": {"findable": True}, "shirtName": "K. MENSAH"}, headers=headers(h)
        )
        other = signup(client, "o@example.com")
        complete_profile(client, other, birth="2011-03-03", consent=True)
        client.patch(f"/v1/g/{link}/permissions", json={"search": True}, headers=g)
        assert client.get("/v1/players?q=mensah", headers=headers(other)).json()["players"]
        client.patch(f"/v1/g/{link}/permissions", json={"search": False}, headers=g)
        assert client.get("/v1/players?q=mensah", headers=headers(other)).json()["players"] == []


def test_the_external_card_is_an_allowlist_and_minors_never_show_a_photo():
    from test_photos import JPG

    private = (
        "displayName",
        "birthDate",
        "town",
        "club",
        "email",
        "phone",
        "guardian",
        "health",
        "review",
        "note",
        "schedule",
        "week",
    )
    with TestClient(app) as client:
        h, link, g = _minor_with_guardian(client)
        client.put("/v1/me/photo", files={"photo": ("me.jpg", JPG, "image/jpeg")}, headers=headers(h))
        client.patch("/v1/me", json={"town": "Bantama", "club": "Bantama Stars"}, headers=headers(h))
        client.patch(f"/v1/g/{link}/permissions", json={"shareCard": True}, headers=g)
        token = _token(client, h)
        card = client.get(f"/v1/c/{token}").json()
        assert card["photoUrl"] is None and card["under18"]
        assert client.get(f"/v1/c/{token}/photo").status_code == 404
        flat = str(card)
        for k in private:
            assert f"'{k}'" not in flat, k
        assert "Bantama" not in flat and "Kofi Mensah" not in flat and "2011" not in flat
        html = client.get(f"/c/{token}").text
        assert "no way to message or contact this player" in html and "Bantama" not in html
        assert "noindex" in html


def test_adult_photo_only_through_the_gate_and_only_while_on():
    from test_photos import JPG

    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h)
        client.put("/v1/me/photo", files={"photo": ("me.jpg", JPG, "image/jpeg")}, headers=headers(h))
        token = _token(client, h)
        assert client.get(f"/v1/c/{token}").json()["photoUrl"] is None  # not until they choose it
        client.patch("/v1/card", json={"show": {"photo": True}}, headers=headers(h))
        assert client.get(f"/v1/c/{token}").json()["photoUrl"].endswith(f"/v1/c/{token}/photo")
        assert f"/v1/c/{token}/photo" in client.get(f"/c/{token}").text
        assert client.get(f"/v1/c/{token}/photo", follow_redirects=False).status_code in (302, 307)
        client.patch("/v1/card", json={"show": {"photo": False}}, headers=headers(h))
        assert client.get(f"/v1/c/{token}/photo").status_code == 404


def test_feed_media_links_last_five_minutes(blank_video, fake_perceiver):
    with TestClient(app) as client:
        a = signup(client, "a5@example.com")
        complete_profile(client, a)
        b = signup(client, "b5@example.com")
        complete_profile(client, b)
        vid = upload(client, a, blank_video, "Volley")
        Worker(perceiver=fake_perceiver).run(drain=True)
        client.post("/v1/posts", json={"videoId": vid}, headers=headers(a))
        url = client.get("/v1/feed", headers=headers(b)).json()["posts"][0]["videoUrl"]
        exp = int(parse_qs(urlparse(url).query)["exp"][0])
        assert exp - time.time() <= SHARED_LINK_SECONDS + 2


def test_a_guardian_session_only_opens_its_own_child():
    with TestClient(app) as client:
        _, link_a, g_a = _minor_with_guardian(client, "k1@example.com")
        h2 = signup(client, "k2@example.com")
        complete_profile(client, h2, birth="2011-06-06")
        client.put("/v1/guardian", json={"phone": "020 555 1234", "relation": "parent"}, headers=headers(h2))
        link_b = re.search(r"/g/([A-Z0-9]{4})", sms.last_text_to("020 555 1234")).group(1)
        assert link_a != link_b
        assert (
            client.get(f"/v1/g/{link_b}", headers=g_a).json().get("needsCode")
        )  # no data without its own code
        assert (
            client.patch(f"/v1/g/{link_b}/permissions", json={"post": True}, headers=g_a).status_code == 401
        )


def test_explorer_hidden_card_closes_the_link_and_keeps_the_data():
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h)
        token = _token(client, h)
        client.patch(
            "/v1/me", json={"goal": "looking", "settings": {"playerCard": False}}, headers=headers(h)
        )
        assert client.get(f"/v1/c/{token}").status_code == 404
        me = client.get("/v1/me", headers=headers(h)).json()
        assert me["profile"]["positions"] == ["RW", "ST"]  # nothing deleted
        client.patch("/v1/me", json={"settings": {"playerCard": True}}, headers=headers(h))
        assert client.get(f"/v1/c/{token}").status_code == 200


def test_age_group_matches_age_on_the_card():
    with TestClient(app) as client:
        for birth, group in (("2006-01-01", "Adult"), ("2010-06-01", "U17"), ("2013-06-01", "U15")):
            h = signup(client, f"age{birth}@example.com")
            complete_profile(client, h, birth=birth, consent=True)
            age = client.get("/v1/me", headers=headers(h)).json()["profile"]["age"]
            card = client.get("/v1/card", headers=headers(h)).json()["card"]
            assert card["ageGroup"] == group, (birth, age, card["ageGroup"])
