"""Games at pitches, challenge tries compared, Home's rings and countdown."""

from __future__ import annotations

from datetime import UTC, date, datetime, timedelta

from fastapi.testclient import TestClient
from sqlalchemy import select, update
from test_pitchside import _player
from test_player_api import headers

from pep import db
from pep.api.app import app
from pep.players import pitchside, store


def _pitch(client, h) -> str:
    v = client.post(
        "/v1/pitches",
        json={"name": "Bantama community field", "surface": "grass", "size": "5-a-side", "town": "Kumasi"},
        headers=headers(h),
    ).json()
    return v["pitches"][0]["id"]


def _soon(hours: int = 48) -> str:
    return (datetime.now(UTC) + timedelta(hours=hours)).isoformat()


def test_games_count_interest_and_hide_who():
    with TestClient(app) as client:
        host = _player(client, "host@example.com", "Ama Mensah", "A. MENSAH", birth="2000-01-01")
        b = _player(client, "b@example.com", "Yaw Darko", birth="2001-01-01")
        pid = _pitch(client, host)
        g = client.post(
            "/v1/games",
            json={
                "title": "Saturday 5-a-side",
                "kind": "match",
                "pitchId": pid,
                "startsAt": _soon(),
                "players": 10,
            },
            headers=headers(host),
        )
        assert g.status_code == 201, g.text
        game = g.json()
        assert game["interested"] == 0 and game["mine"] and game["players"] == 10
        assert game["host"]["shirtName"] == "A. MENSAH" and "Ama Mensah" not in str(game)

        listed = client.get("/v1/games", headers=headers(b)).json()["games"]
        assert [x["id"] for x in listed] == [game["id"]]
        after = client.put(f"/v1/games/{game['id']}/interest", headers=headers(b)).json()
        assert after["interested"] == 1 and after["interestedByMe"]
        # Twice is still once (idempotent), and nobody can see who.
        again = client.put(f"/v1/games/{game['id']}/interest", headers=headers(b)).json()
        assert again["interested"] == 1
        seen = client.get(f"/v1/games/{game['id']}", headers=headers(host)).json()
        assert (
            seen["interested"] == 1
            and "Yaw" not in str(seen)
            and "interestedBy" not in str(seen).replace("interestedByMe", "")
        )

        at = client.get(f"/v1/pitches/{pid}/games", headers=headers(b)).json()
        assert at["pitch"]["name"] == "Bantama community field" and len(at["games"]) == 1
        places = client.get("/v1/games", headers=headers(b)).json()["places"]
        assert places[0]["id"] == pid and places[0]["comingUp"] == 1

        out = client.delete(f"/v1/games/{game['id']}/interest", headers=headers(b)).json()
        assert out["interested"] == 0
        # Only the host can call it off; then it's gone for everyone.
        assert client.delete(f"/v1/games/{game['id']}", headers=headers(b)).status_code == 404
        assert client.delete(f"/v1/games/{game['id']}", headers=headers(host)).status_code == 204
        assert client.get("/v1/games", headers=headers(b)).json()["games"] == []


def test_games_refuse_contact_details_far_dates_and_other_regions():
    with TestClient(app) as client:
        host = _player(client, "h2@example.com", birth="2000-01-01")
        pid = _pitch(client, host)
        body = {"kind": "casual", "pitchId": pid, "startsAt": _soon(), "players": 8}
        assert (
            client.post(
                "/v1/games", json=body | {"title": "Call 0244 123 456"}, headers=headers(host)
            ).status_code
            == 422
        )
        far = body | {"title": "Kickabout", "startsAt": _soon(24 * 90)}
        assert client.post("/v1/games", json=far, headers=headers(host)).status_code == 422
        other = body | {"title": "Kickabout", "pitchId": "nope"}
        assert client.post("/v1/games", json=other, headers=headers(host)).status_code == 422


def test_under_18_needs_the_guardians_games_yes():
    with TestClient(app) as client:
        adult = _player(client, "adult@example.com", birth="2000-01-01")
        kid = _player(client, "kid@example.com", birth="2011-05-01")
        pid = _pitch(client, adult)
        game = client.post(
            "/v1/games",
            json={"title": "Kickabout", "kind": "casual", "pitchId": pid, "startsAt": _soon(), "players": 8},
            headers=headers(adult),
        ).json()
        listed = client.get("/v1/games", headers=headers(kid)).json()
        assert listed["canJoin"] is False
        assert client.put(f"/v1/games/{game['id']}/interest", headers=headers(kid)).status_code == 403
        hosted = client.post(
            "/v1/games",
            json={"title": "Mine", "kind": "casual", "pitchId": pid, "startsAt": _soon(), "players": 8},
            headers=headers(kid),
        )
        assert hosted.status_code == 403


def _set_result(video_id: str, metric: str, value: float) -> None:
    with db.engine().begin() as c:
        job = c.execute(select(store.videos.c.job_id).where(store.videos.c.id == video_id)).scalar_one()
        c.execute(
            update(db.jobs)
            .where(db.jobs.c.id == job)
            .values(status="READY", result={"metrics": {metric: value}})
        )


def _try(client, h, blank_video, cid: str) -> str:
    with blank_video.open("rb") as f:
        r = client.post(
            "/v1/videos",
            files={"video": ("c.mp4", f, "video/mp4")},
            data={"meta": f'{{"title": "Go", "challenge": "{cid}"}}'},
            headers=headers(h),
        )
    assert r.status_code == 202, r.text
    return r.json()["id"]


def test_a_try_compares_with_your_last_best_never_with_everyone(blank_video):
    with TestClient(app) as client:
        cur = pitchside.this_week()
        a = _player(client, "t1@example.com")
        b = _player(client, "t2@example.com")
        first = _try(client, a, blank_video, cur["id"])
        assert client.get(f"/v1/videos/{first}", headers=headers(a)).json()["challengeId"] == cur["id"]
        counting = client.get(f"/v1/challenges/tries/{first}", headers=headers(a)).json()
        assert counting["counting"] is True and counting["thisTry"] is None

        better, worse = (10.0, 12.0) if cur["lower"] else (19.0, 15.0)
        _set_result(first, cur["metric"], worse)
        second = _try(client, a, blank_video, cur["id"])
        _set_result(second, cur["metric"], better)
        other = _try(client, b, blank_video, cur["id"])
        _set_result(other, cur["metric"], worse)

        nums = {n["metric"]: n for n in client.get("/v1/progress", headers=headers(a)).json()["numbers"]}
        assert [x["value"] for x in nums[cur["metric"]]["results"]] == [worse, better]
        assert nums[cur["metric"]]["best"] == better and nums[cur["metric"]]["results"][0]["source"] == "test"
        r = client.get(f"/v1/challenges/tries/{second}", headers=headers(a)).json()
        assert r["thisTry"] == better and r["lastBest"] == worse and r["newBest"] is True
        # D3 / Stage 5: other players' best and average aren't sent (unvalidated
        # comparisons); how many tried is participation, not a comparison.
        assert r["players"] == 2 and r["best"] is None and r["average"] is None
        assert r["shown"]["best"] is None
        # Someone else's try is theirs alone.
        assert client.get(f"/v1/challenges/tries/{other}", headers=headers(a)).status_code == 404


def test_rings_and_countdown_on_home():
    with TestClient(app) as client:
        h = _player(client, "home@example.com")
        p = client.get("/v1/progress", headers=headers(h)).json()
        assert p["countdown"] is None
        assert [r["kind"] for r in p["rings"]][:1] == ["train"]  # Pep's sessions are planned by default
        assert all(r["planned"] > 0 for r in p["rings"])

        day = date.today() + timedelta(days=10)
        r = client.patch(
            "/v1/me",
            json={
                "settings": {
                    "countdown": {"title": "School team trials", "date": day.isoformat(), "kind": "school"}
                }
            },
            headers=headers(h),
        )
        assert r.status_code == 200, r.text
        cd = client.get("/v1/progress", headers=headers(h)).json()["countdown"]
        assert cd["title"] == "School team trials" and cd["daysLeft"] == 10
        plans = [d["plan"] for d in cd["days"]]
        assert plans[-1] == "day" and plans[-3:-1] == ["easy", "easy"] and set(plans[:-3]) == {"train"}
