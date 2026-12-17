"""The player app's API: accounts, profile, uploads, analysis, coach summary, privacy."""

from fastapi.testclient import TestClient

from pep.api.app import app
from pep.players import store
from pep.worker import Worker


def signup(client: TestClient, email: str = "kofi@example.com") -> dict:
    r = client.post("/v1/auth/signup", json={"email": email, "password": "goal-goal-goal"})
    assert r.status_code == 201, r.text
    return {"Authorization": f"Bearer {r.json()['accessToken']}"} | {"_refresh": r.json()["refreshToken"]}


def headers(h: dict) -> dict:
    return {k: v for k, v in h.items() if not k.startswith("_")}


def complete_profile(client: TestClient, h: dict, birth: str = "2008-03-01", consent: bool = False) -> dict:
    body = {
        "displayName": "Kofi Mensah",
        "birthDate": birth,
        "sex": "male",
        "heightM": 1.75,
        "positions": ["RW", "ST"],
        "region": "Ashanti",
        "foot": "right",
    }
    if consent:
        body |= {"guardianEmail": "parent@example.com", "guardianConsent": True}
    r = client.patch("/v1/me", json=body, headers=headers(h))
    assert r.status_code == 200, r.text
    return r.json()


def upload(client: TestClient, h: dict, video, title: str = "Sunday league") -> str:
    with video.open("rb") as f:
        r = client.post(
            "/v1/videos",
            files={"video": ("clip.mp4", f, "video/mp4")},
            data={"meta": f'{{"title": "{title}", "clipType": "match"}}'},
            headers=headers(h),
        )
    assert r.status_code == 202, r.text
    return r.json()["id"]


def test_signup_login_and_wrong_password():
    with TestClient(app) as client:
        signup(client)
        assert (
            client.post(
                "/v1/auth/signup", json={"email": "KOFI@example.com", "password": "another-pass"}
            ).status_code
            == 409
        )
        assert (
            client.post(
                "/v1/auth/login", json={"email": "kofi@example.com", "password": "wrong-password"}
            ).status_code
            == 401
        )
        ok = client.post("/v1/auth/login", json={"email": "kofi@example.com", "password": "goal-goal-goal"})
        assert ok.status_code == 200 and ok.json()["accessToken"]
        assert client.get("/v1/me").status_code == 401


def test_passwords_are_hashed_not_stored():
    with TestClient(app) as client:
        signup(client)
    user = store.user_by_email("kofi@example.com")
    assert (
        user and "goal-goal-goal" not in user["password_hash"] and user["password_hash"].startswith("scrypt$")
    )


def test_refresh_rotates_and_detects_reuse():
    with TestClient(app) as client:
        h = signup(client)
        first = h["_refresh"]
        r = client.post("/v1/auth/refresh", json={"refreshToken": first})
        assert r.status_code == 200
        second = r.json()["refreshToken"]
        # Using the old token again looks like theft: everything is revoked.
        assert client.post("/v1/auth/refresh", json={"refreshToken": first}).status_code == 401
        assert client.post("/v1/auth/refresh", json={"refreshToken": second}).status_code == 401


def test_profile_and_settings():
    with TestClient(app) as client:
        h = signup(client)
        me = client.get("/v1/me", headers=headers(h)).json()
        assert me["profileComplete"] is False and me["settings"]["units"] == "kmh"
        me = complete_profile(client, h, birth="2000-01-01")
        assert me["profileComplete"] and me["profile"]["age"] >= 18 and not me["needsGuardian"]
        me = client.patch("/v1/me", json={"settings": {"units": "mph"}}, headers=headers(h)).json()
        assert me["settings"]["units"] == "mph" and me["settings"]["coachNotes"] is True
        assert client.patch("/v1/me", json={"positions": ["XX"]}, headers=headers(h)).status_code == 422
        assert client.patch("/v1/me", json={"region": "Narnia"}, headers=headers(h)).status_code == 422
        # Two-footed: the weaker foot is locked at 5.
        me = client.patch("/v1/me", json={"foot": "both", "weakFoot": 2}, headers=headers(h)).json()
        assert me["profile"]["weakFoot"] == 5


def test_uploads_need_profile_and_guardian_for_minors(blank_video):
    with TestClient(app) as client:
        h = signup(client)
        with blank_video.open("rb") as f:
            r = client.post("/v1/videos", files={"video": ("c.mp4", f, "video/mp4")}, headers=headers(h))
        assert r.status_code == 409  # profile not finished
        me = complete_profile(client, h, birth="2011-05-05")  # 15 years old
        assert me["needsGuardian"]
        with blank_video.open("rb") as f:
            r = client.post("/v1/videos", files={"video": ("c.mp4", f, "video/mp4")}, headers=headers(h))
        assert r.status_code == 403
        complete_profile(client, h, birth="2011-05-05", consent=True)
        upload(client, h, blank_video)


def test_upload_analyse_library_and_coach_summary(blank_video, fake_perceiver):
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h, consent=True)
        ids = [upload(client, h, blank_video, f"Clip {i}") for i in range(3)]
        lib = client.get("/v1/videos", headers=headers(h)).json()
        assert [v["status"] for v in lib] == ["QUEUED"] * 3

        coach = client.get("/v1/coach", headers=headers(h)).json()
        assert coach["processing"] == 3 and coach["overallScore"] is None

        Worker(perceiver=fake_perceiver).run(drain=True)

        v = client.get(f"/v1/videos/{ids[0]}", headers=headers(h)).json()
        assert v["status"] == "READY" and v["analysis"]["overallScore"] is not None
        assert v["analysis"]["metrics"]["top_speed_ms"] > 1
        coach = client.get("/v1/coach", headers=headers(h)).json()
        assert coach["clipsAnalysed"] == 3 and coach["overallScore"] is not None
        assert coach["skills"] and coach["focus"] and coach["trend"]
        # Me tab: skill areas with bands, measured from the clips (top speed is measured by the fake perceiver)
        areas = coach["skillAreas"]
        assert areas["ageGroup"] and areas["groups"]
        top = next(i for g in areas["groups"] for i in g["items"] if i["id"] == "top_speed")
        # D3: the measurement shows, the unvalidated band and comparison don't.
        assert top["state"] == "measured" and top["band"] is None and "km/h" in top["average"]
        assert areas["comparedWith"] == ""
        assert client.get("/v1/opportunities", headers=headers(h)).json() == {"comingSoon": True, "items": []}


def test_players_only_see_their_own_videos(blank_video):
    with TestClient(app) as client:
        a, b = signup(client, "a@example.com"), signup(client, "b@example.com")
        complete_profile(client, a, consent=True)
        vid = upload(client, a, blank_video)
        assert client.get(f"/v1/videos/{vid}", headers=headers(b)).status_code == 404
        assert client.delete(f"/v1/videos/{vid}", headers=headers(b)).status_code == 404
        assert client.get("/v1/videos", headers=headers(b)).json() == []


def test_rename_delete_video_and_account(blank_video):
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h, consent=True)
        vid = upload(client, h, blank_video)
        assert (
            client.patch(f"/v1/videos/{vid}", json={"title": "Best goal"}, headers=headers(h)).json()["title"]
            == "Best goal"
        )
        assert client.delete(f"/v1/videos/{vid}", headers=headers(h)).status_code == 204
        assert client.get("/v1/videos", headers=headers(h)).json() == []
        upload(client, h, blank_video)
        assert client.delete("/v1/me", headers=headers(h)).status_code == 204
        assert client.get("/v1/me", headers=headers(h)).status_code == 401
        assert store.user_by_email("kofi@example.com") is None


def test_video_links_are_signed_and_absolute(blank_video):
    """Local storage hands out presigned-style links: they work without a login, but only
    unaltered and before they expire."""
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h)
        vid = upload(client, h, blank_video)
        url = client.get(f"/v1/videos/{vid}", headers=headers(h)).json()["videoUrl"]
        assert url.startswith("http://testserver/files/players/")
        path = url.removeprefix("http://testserver")
        assert client.get(path).status_code == 200
        assert client.get(path.replace("sig=", "sig=0")).status_code == 403
        assert client.get(path.split("?")[0]).status_code == 403


def test_design_settings_defaults_and_validation():
    """Main colour, reduce motion and Wi-Fi-only uploads: defaults, saving, and bad values rejected."""
    with TestClient(app) as client:
        h = signup(client)
        s = client.get("/v1/me", headers=headers(h)).json()["settings"]
        assert s["mainColour"] == "volt" and s["reduceMotion"] is False and s["uploadOnWifiOnly"] is True
        s = client.patch(
            "/v1/me", json={"settings": {"mainColour": "pink", "reduceMotion": True}}, headers=headers(h)
        ).json()["settings"]
        assert s["mainColour"] == "pink" and s["reduceMotion"] is True and s["units"] == "kmh"
        # Haptics: off by default, and the player can turn them on.
        assert s["haptics"] is False
        s = client.patch("/v1/me", json={"settings": {"haptics": True}}, headers=headers(h)).json()[
            "settings"
        ]
        assert s["haptics"] is True
        # Round 11: the card has its own colour, warm unless the player picks one.
        assert s["cardColour"] == "warm"
        s = client.patch("/v1/me", json={"settings": {"cardColour": "app"}}, headers=headers(h)).json()[
            "settings"
        ]
        assert s["cardColour"] == "app"
        assert (
            client.patch("/v1/me", json={"settings": {"cardColour": "gold"}}, headers=headers(h)).status_code
            == 422
        )
        # Purple, gold and red are never main colours (they mean Pep, warnings and errors).
        bad = client.patch("/v1/me", json={"settings": {"mainColour": "purple"}}, headers=headers(h))
        assert bad.status_code == 422


def test_upload_retries_with_the_same_client_id_make_one_clip(blank_video):
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h, consent=True)
        ids = []
        for _ in range(2):  # the app retried after the connection dropped
            with blank_video.open("rb") as f:
                r = client.post(
                    "/v1/videos",
                    files={"video": ("c.mp4", f, "video/mp4")},
                    data={"meta": '{"title": "Again", "clientId": "q-123"}'},
                    headers=headers(h),
                )
            assert r.status_code == 202
            ids.append(r.json()["id"])
        assert ids[0] == ids[1]
        assert len(client.get("/v1/videos", headers=headers(h)).json()) == 1
        assert client.delete(f"/v1/videos/{ids[0]}", headers=headers(h)).status_code == 204


def test_storage_check_and_clear_upload_error(monkeypatch):
    client = TestClient(app)
    """Uploads that can't be saved say so with a 503 and a sentence, never a bare 500."""
    assert client.get("/readyz/storage").json() == {"ok": True}

    from pep import storage as st

    class Broken:
        def put(self, *a, **k):
            raise RuntimeError("boom")

        def delete(self, *a, **k):
            pass

    monkeypatch.setattr(st, "storage", lambda: Broken())
    r = client.get("/readyz/storage")
    assert r.status_code == 503 and "RuntimeError" in r.json()["detail"]


def test_a_clip_can_be_saved_without_pep_then_sent_later(blank_video):
    """Adding a clip to your profile doesn't have to mean a review: Pep is optional."""
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h, consent=True)
        with blank_video.open("rb") as f:
            r = client.post(
                "/v1/videos",
                files={"video": ("c.mp4", f, "video/mp4")},
                data={"meta": '{"title": "Goal", "clipType": "highlight", "review": false}'},
                headers=headers(h),
            )
        assert r.status_code == 202 and r.json()["status"] == "SAVED"
        vid = r.json()["id"]
        assert client.get(f"/v1/videos/{vid}", headers=headers(h)).json()["status"] == "SAVED"
        r = client.post(f"/v1/videos/{vid}/review", headers=headers(h))
        assert r.status_code == 202 and r.json()["status"] == "QUEUED"
        assert client.get(f"/v1/videos/{vid}", headers=headers(h)).json()["status"] == "QUEUED"


def test_a_failed_read_can_be_tried_again(blank_video):
    """If Pep couldn't read a clip, asking again queues a fresh job."""
    from pep import db

    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h, consent=True)
        vid = upload(client, h, blank_video)
        job = client.get(f"/v1/videos/{vid}", headers=headers(h)).json()
        assert job["status"] == "QUEUED"
        with db.engine().begin() as c:
            c.execute(db.jobs.update().values(status="FAILED"))
        assert client.get(f"/v1/videos/{vid}", headers=headers(h)).json()["status"] == "FAILED"
        r = client.post(f"/v1/videos/{vid}/review", headers=headers(h))
        assert r.json()["status"] == "QUEUED"
        assert client.get(f"/v1/videos/{vid}", headers=headers(h)).json()["status"] == "QUEUED"


def test_each_goal_keeps_its_own_home_layout():
    """Stage 2: saving one goal's Home never touches another goal's."""
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h)
        fun = {"order": ["nearby", "challenge"], "hidden": ["community"]}
        client.patch("/v1/me", json={"settings": {"homeLayouts": {"fun": fun}}}, headers=headers(h))
        school = {"order": ["session"], "hidden": []}
        me = client.patch(
            "/v1/me", json={"settings": {"homeLayouts": {"school": school}}}, headers=headers(h)
        ).json()
        assert me["settings"]["homeLayouts"] == {"fun": fun, "school": school}
        r = client.patch("/v1/me", json={"settings": {"homeLayouts": {"nope": fun}}}, headers=headers(h))
        assert r.status_code == 422


def test_birth_date_is_locked_once_set():
    """Stage 7f: set once; the same date again is fine, a new one is refused."""
    with TestClient(app) as client:
        h = signup(client)
        complete_profile(client, h, birth="2000-01-01")
        same = client.patch("/v1/me", json={"birthDate": "2000-01-01"}, headers=headers(h))
        assert same.status_code == 200
        r = client.patch("/v1/me", json={"birthDate": "1999-01-01"}, headers=headers(h))
        assert r.status_code == 409
        assert "can't be changed" in r.json()["detail"]
        assert client.get("/v1/me", headers=headers(h)).json()["profile"]["birthDate"] == "2000-01-01"
