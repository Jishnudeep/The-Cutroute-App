from datetime import date, datetime, timedelta, timezone
import uuid
import pytest
from httpx import ASGITransport, AsyncClient

from backend.main import app
from backend.schemas.common import ReviewType
from backend.services import dates as dates_service
from backend.services.ai.review_snapshot import build_review_snapshot


def _add_session(
    fake_db,
    *,
    sid: str,
    user_id: str,
    local_date: str,
    start_iso: str,
    end_iso: str | None = None,
    status: str = "completed",
):
    fake_db.table("workout_sessions").insert({
        "id": sid,
        "user_id": user_id,
        "start_time": start_iso,
        "end_time": end_iso,
        "status": status,
        "local_date": local_date,
    })


def _add_set(
    fake_db,
    *,
    user_id: str,
    session_id: str,
    exercise_id: str | None,
    exercise_name: str,
    set_number: int = 1,
    reps: int = 10,
    weight_kg: float = 60.0,
    completed: bool = True,
    logged_at: str = "2026-12-20T10:15:00Z",
):
    fake_db.table("workout_sets_logged").insert({
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "session_id": session_id,
        "exercise_id": exercise_id,
        "exercise_name": exercise_name,
        "set_number": set_number,
        "reps": reps,
        "weight_kg": weight_kg,
        "completed": completed,
        "logged_at": logged_at,
    })


# --- GET /api/workouts/stats ---


@pytest.mark.asyncio
async def test_workouts_stats_and_lifts_require_auth_401():
    saved = dict(app.dependency_overrides)
    app.dependency_overrides.clear()
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as ac:
            assert (await ac.get("/api/workouts/stats")).status_code == 401
            assert (await ac.get("/api/exercises/lifts")).status_code == 401
    finally:
        app.dependency_overrides.update(saved)


@pytest.mark.asyncio
@pytest.mark.parametrize("bad_weeks", [0, -1, 54, "bad"])
async def test_workouts_stats_invalid_weeks_422(client, bad_weeks):
    res = await client.get(f"/api/workouts/stats?weeks={bad_weeks}")
    assert res.status_code == 422


@pytest.mark.asyncio
async def test_workouts_stats_route_not_shadowed_and_empty_shape(client, fake_db, monkeypatch):
    # Monday 2026-12-21, Tuesday 2026-12-22
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})

    res = await client.get("/api/workouts/stats?weeks=4")
    assert res.status_code == 200
    body = res.json()
    assert len(body["weeks"]) == 4
    assert [w["week_start"] for w in body["weeks"]] == [
        "2026-11-30",
        "2026-12-07",
        "2026-12-14",
        "2026-12-21",
    ]
    assert all(w["volume_kg"] == 0.0 and w["sets"] == 0 and w["minutes"] == 0 and w["sessions"] == 0 for w in body["weeks"])
    assert body["last_7_days"] == {"volume_kg": 0.0, "sets": 0, "minutes": 0, "sessions": 0}
    assert body["muscles"] == []
    assert body["first_workout_date"] is None


@pytest.mark.asyncio
async def test_workouts_stats_matches_weekly_review_snapshot_totals(client, fake_db, monkeypatch):
    # Today: Tuesday 2026-12-22; last_7_days = 2026-12-16 .. 2026-12-22
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert({"id": "ex-1", "user_id": "user-a", "name": "Bench", "name_key": "bench", "muscle_group": "chest"})

    # Counted session 1 (completed with 2 completed sets and 1 uncompleted set)
    _add_session(fake_db, sid="s1", user_id="user-a", local_date="2026-12-18", start_iso="2026-12-18T10:00:00Z", end_iso="2026-12-18T10:45:00Z", status="completed")
    _add_set(fake_db, user_id="user-a", session_id="s1", exercise_id="ex-1", exercise_name="Bench", reps=10, weight_kg=80.0, completed=True)
    _add_set(fake_db, user_id="user-a", session_id="s1", exercise_id="ex-1", exercise_name="Bench", set_number=2, reps=8, weight_kg=85.0, completed=True)
    _add_set(fake_db, user_id="user-a", session_id="s1", exercise_id="ex-1", exercise_name="Bench", set_number=3, reps=8, weight_kg=85.0, completed=False)

    # Counted session 2 (completed with 1 completed set)
    _add_session(fake_db, sid="s2", user_id="user-a", local_date="2026-12-21", start_iso="2026-12-21T10:00:00Z", end_iso="2026-12-21T10:30:00Z", status="completed")
    _add_set(fake_db, user_id="user-a", session_id="s2", exercise_id="ex-1", exercise_name="Bench", reps=5, weight_kg=100.0, completed=True)

    # Cancelled session with completed set -> ignored
    _add_session(fake_db, sid="s-cancel", user_id="user-a", local_date="2026-12-19", start_iso="2026-12-19T10:00:00Z", end_iso="2026-12-19T10:30:00Z", status="cancelled")
    _add_set(fake_db, user_id="user-a", session_id="s-cancel", exercise_id="ex-1", exercise_name="Bench", reps=10, weight_kg=100.0, completed=True)

    # In-progress session with completed set -> ignored
    _add_session(fake_db, sid="s-prog", user_id="user-a", local_date="2026-12-20", start_iso="2026-12-20T10:00:00Z", status="in_progress")
    _add_set(fake_db, user_id="user-a", session_id="s-prog", exercise_id="ex-1", exercise_name="Bench", reps=10, weight_kg=100.0, completed=True)

    # Completed session with NO completed sets -> ignored
    _add_session(fake_db, sid="s-empty", user_id="user-a", local_date="2026-12-22", start_iso="2026-12-22T09:00:00Z", end_iso="2026-12-22T09:20:00Z", status="completed")
    _add_set(fake_db, user_id="user-a", session_id="s-empty", exercise_id="ex-1", exercise_name="Bench", reps=10, weight_kg=50.0, completed=False)

    # Another user's session -> ignored
    _add_session(fake_db, sid="s-other", user_id="user-b", local_date="2026-12-22", start_iso="2026-12-22T08:00:00Z", end_iso="2026-12-22T09:00:00Z", status="completed")
    _add_set(fake_db, user_id="user-b", session_id="s-other", exercise_id="ex-1", exercise_name="Bench", reps=10, weight_kg=200.0, completed=True)

    snapshot = await build_review_snapshot(
        fake_db,
        user_id="user-a",
        review_type=ReviewType.WEEKLY,
        target_date=date(2026, 12, 22),
        local_today=date(2026, 12, 22),
    )
    res = await client.get("/api/workouts/stats?weeks=4")
    assert res.status_code == 200
    last7 = res.json()["last_7_days"]

    assert last7["sessions"] == snapshot["totals"]["workouts"] == 2
    assert last7["sets"] == snapshot["totals"]["sets"] == 3
    assert last7["volume_kg"] == float(snapshot["totals"]["total_lifted_kg"]) == 1980.0
    assert last7["minutes"] == 75
    assert res.json()["first_workout_date"] == "2026-12-18"


@pytest.mark.asyncio
async def test_workouts_stats_muscles_archived_deleted_and_28_day_gate(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert([
        {"id": "ex-q", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads", "is_archived": False},
        {"id": "ex-c", "user_id": "user-a", "name": "Old Fly", "name_key": "old fly", "muscle_group": "chest", "is_archived": True},
    ])

    # Workout 27 days ago (2026-11-25) -> NOT yet 28 days old
    _add_session(fake_db, sid="s-old", user_id="user-a", local_date="2026-11-25", start_iso="2026-11-25T10:00:00Z", end_iso="2026-11-25T10:40:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-old", exercise_id="ex-c", exercise_name="Old Fly", reps=10, weight_kg=20.0)
    # Deleted exercise set counts in totals but no muscle
    _add_set(fake_db, user_id="user-a", session_id="s-old", exercise_id="ex-deleted", exercise_name="Gone", reps=10, weight_kg=10.0)

    res_27 = await client.get("/api/workouts/stats?weeks=4")
    assert res_27.status_code == 200
    assert res_27.json()["first_workout_date"] == "2026-11-25"
    # avg_sets_4w is null before 28 days old; chest has 0 in last 7d and avg null so omitted
    assert res_27.json()["muscles"] == []

    # Add recent quads set (2 sets)
    _add_session(fake_db, sid="s-new", user_id="user-a", local_date="2026-12-21", start_iso="2026-12-21T10:00:00Z", end_iso="2026-12-21T10:30:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-new", exercise_id="ex-q", exercise_name="Squat", reps=10, weight_kg=100.0)
    _add_set(fake_db, user_id="user-a", session_id="s-new", exercise_id="ex-q", exercise_name="Squat", set_number=2, reps=10, weight_kg=100.0)
    _add_set(fake_db, user_id="user-a", session_id="s-new", exercise_id="ex-deleted", exercise_name="Gone", set_number=3, reps=5, weight_kg=50.0)

    res_still_27 = await client.get("/api/workouts/stats?weeks=4")
    assert res_still_27.json()["muscles"] == [{"muscle_group": "quads", "sets_7d": 2, "avg_sets_4w": None}]
    assert res_still_27.json()["last_7_days"]["sets"] == 3

    # Advance 1 day (2026-12-23): first_workout_date 2026-11-25 is now 28 days old!
    # 28-day window ending 2026-12-23 is 2026-11-26 .. 2026-12-23 (quads=2 -> avg 0.5). Add one chest set on 2026-11-26 (archived counts)
    _add_session(fake_db, sid="s-26", user_id="user-a", local_date="2026-11-26", start_iso="2026-11-26T10:00:00Z", end_iso="2026-11-26T10:20:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-26", exercise_id="ex-c", exercise_name="Old Fly", reps=10, weight_kg=20.0)
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 23, 12, 0, tzinfo=timezone.utc))

    res_28 = await client.get("/api/workouts/stats?weeks=4")
    assert res_28.json()["muscles"] == [
        {"muscle_group": "quads", "sets_7d": 2, "avg_sets_4w": 0.5},
        {"muscle_group": "chest", "sets_7d": 0, "avg_sets_4w": 0.2},
    ]


@pytest.mark.asyncio
async def test_workouts_stats_pages_over_100_sessions_and_1000_sets(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert({"id": "ex-1", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads"})

    # 110 sessions, 10 sets each = 1100 sets
    base = date(2026, 12, 22) - timedelta(days=109)
    for i in range(110):
        d_str = (base + timedelta(days=i)).isoformat()
        sid = f"sess-{i:03d}"
        _add_session(
            fake_db,
            sid=sid,
            user_id="user-a",
            local_date=d_str,
            start_iso=f"{d_str}T10:00:00Z",
            end_iso=f"{d_str}T10:30:00Z",
        )
        for j in range(10):
            _add_set(
                fake_db,
                user_id="user-a",
                session_id=sid,
                exercise_id="ex-1",
                exercise_name="Squat",
                set_number=j + 1,
                reps=5,
                weight_kg=100.0,
                logged_at=f"{d_str}T10:{j:02d}:00Z",
            )

    res = await client.get("/api/workouts/stats?weeks=20")
    assert res.status_code == 200
    body = res.json()
    assert sum(w["sessions"] for w in body["weeks"]) == 110
    assert sum(w["sets"] for w in body["weeks"]) == 1100
    assert sum(w["volume_kg"] for w in body["weeks"]) == 1100 * 500.0
    assert body["first_workout_date"] == base.isoformat()


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "tz, fixed_utc, expected_last_week_start",
    [
        # Sunday 2026-12-20 23:59 in Kolkata -> week started Monday 2026-12-14
        ("Asia/Kolkata", datetime(2026, 12, 20, 18, 29, tzinfo=timezone.utc), "2026-12-14"),
        # Monday 2026-12-21 00:01 in Kolkata -> week started Monday 2026-12-21
        ("Asia/Kolkata", datetime(2026, 12, 20, 18, 31, tzinfo=timezone.utc), "2026-12-21"),
        # Sunday 2026-12-20 23:59 in LA -> week started 2026-12-14
        ("America/Los_Angeles", datetime(2026, 12, 21, 7, 59, tzinfo=timezone.utc), "2026-12-14"),
        # Monday 2026-12-21 00:01 in LA -> week started 2026-12-21
        ("America/Los_Angeles", datetime(2026, 12, 21, 8, 1, tzinfo=timezone.utc), "2026-12-21"),
    ],
)
async def test_workouts_stats_week_boundaries_respect_local_midnight(client, fake_db, monkeypatch, tz, fixed_utc, expected_last_week_start):
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": tz})

    res = await client.get("/api/workouts/stats?weeks=2")
    assert res.status_code == 200
    assert res.json()["weeks"][-1]["week_start"] == expected_last_week_start


# --- GET /api/exercises/lifts ---


@pytest.mark.asyncio
async def test_exercises_lifts_empty(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    res = await client.get("/api/exercises/lifts")
    assert res.status_code == 200
    assert res.json() == []


@pytest.mark.asyncio
async def test_exercises_lifts_matches_history_and_handles_window_bodyweight_archived_deleted_isolation(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert([
        {"id": "ex-bench", "user_id": "user-a", "name": "Bench press", "name_key": "bench press", "muscle_group": "chest", "is_archived": False},
        {"id": "ex-pullup", "user_id": "user-a", "name": "Pull up", "name_key": "pull up", "muscle_group": "lats", "is_archived": False},
        {"id": "ex-old", "user_id": "user-a", "name": "Old row", "name_key": "old row", "muscle_group": "back", "is_archived": True},
        {"id": "ex-unused", "user_id": "user-a", "name": "Unused", "name_key": "unused", "muscle_group": "abs", "is_archived": False},
        {"id": "ex-other", "user_id": "user-b", "name": "Other bench", "name_key": "other bench", "muscle_group": "chest", "is_archived": False},
    ])

    # Old session > 400 days ago (2025-01-01): ex-old only has this one point; ex-bench also has one here
    _add_session(fake_db, sid="s-ancient", user_id="user-a", local_date="2025-01-01", start_iso="2025-01-01T10:00:00Z", end_iso="2025-01-01T10:45:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-ancient", exercise_id="ex-old", exercise_name="Old row", reps=10, weight_kg=50.0, logged_at="2025-01-01T10:10:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-ancient", exercise_id="ex-bench", exercise_name="Bench press", reps=10, weight_kg=60.0, logged_at="2025-01-01T10:15:00Z")

    # Recent sessions
    _add_session(fake_db, sid="s-1", user_id="user-a", local_date="2026-12-10", start_iso="2026-12-10T10:00:00Z", end_iso="2026-12-10T10:45:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-1", exercise_id="ex-bench", exercise_name="Bench press", reps=8, weight_kg=75.0, logged_at="2026-12-10T10:10:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-1", exercise_id="ex-bench", exercise_name="Bench press", set_number=2, reps=10, weight_kg=70.0, completed=False, logged_at="2026-12-10T10:15:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-1", exercise_id="ex-pullup", exercise_name="Pull up", reps=8, weight_kg=0.0, logged_at="2026-12-10T10:20:00Z")

    _add_session(fake_db, sid="s-2", user_id="user-a", local_date="2026-12-20", start_iso="2026-12-20T10:00:00Z", end_iso="2026-12-20T10:45:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-2", exercise_id="ex-bench", exercise_name="Bench press", reps=8, weight_kg=80.0, logged_at="2026-12-20T10:10:00Z")
    # Deleted exercise set -> skipped
    _add_set(fake_db, user_id="user-a", session_id="s-2", exercise_id="ex-gone", exercise_name="Gone", reps=8, weight_kg=80.0, logged_at="2026-12-20T10:15:00Z")

    # In-progress session with pullup weight > 0 should count for bodyweight check? Wait: brief says "every logged set of that exercise (all time) is 0 kg."
    _add_session(fake_db, sid="s-prog", user_id="user-a", local_date="2026-12-22", start_iso="2026-12-22T10:00:00Z", status="in_progress")
    _add_set(fake_db, user_id="user-a", session_id="s-prog", exercise_id="ex-pullup", exercise_name="Pull up", reps=5, weight_kg=0.0, logged_at="2026-12-22T10:05:00Z")

    # Another user's completed session
    _add_session(fake_db, sid="s-other", user_id="user-b", local_date="2026-12-22", start_iso="2026-12-22T09:00:00Z", end_iso="2026-12-22T10:00:00Z")
    _add_set(fake_db, user_id="user-b", session_id="s-other", exercise_id="ex-other", exercise_name="Other bench", reps=5, weight_kg=100.0)

    lifts_res = await client.get("/api/exercises/lifts")
    assert lifts_res.status_code == 200
    lifts = lifts_res.json()

    # Order: latest session newest first, then name -> Bench press (12-20), Pull up (12-10), Old row (2025-01-01)
    assert [l["exercise_id"] for l in lifts] == ["ex-bench", "ex-pullup", "ex-old"]

    bench = lifts[0]
    assert bench["bodyweight"] is False
    # Ancient 2025-01-01 point excluded because bench has recent points in last 400 days
    assert [p["session_id"] for p in bench["points"]] == ["s-1", "s-2"]

    # Matches GET /api/exercises/{id}/history exactly
    hist_res = await client.get("/api/exercises/ex-bench/history?limit=100")
    assert hist_res.status_code == 200
    hist_by_sess = {h["session_id"]: (h["top_weight_kg"], h["top_reps"]) for h in hist_res.json()}
    for pt in bench["points"]:
        assert (pt["top_weight_kg"], pt["top_reps"]) == hist_by_sess[pt["session_id"]]

    pullup = lifts[1]
    assert pullup["bodyweight"] is True

    old = lifts[2]
    assert len(old["points"]) == 1
    assert old["points"][0]["session_id"] == "s-ancient"
    assert old["points"][0]["top_weight_kg"] == 50.0


@pytest.mark.asyncio
async def test_exercises_lifts_pages_over_1000_sets(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert({"id": "ex-1", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads"})

    # 105 sessions * 10 sets = 1050 sets
    base = date(2026, 12, 22) - timedelta(days=104)
    for i in range(105):
        d_str = (base + timedelta(days=i)).isoformat()
        sid = f"l-sess-{i:03d}"
        _add_session(fake_db, sid=sid, user_id="user-a", local_date=d_str, start_iso=f"{d_str}T10:00:00Z", end_iso=f"{d_str}T10:30:00Z")
        for j in range(10):
            _add_set(
                fake_db,
                user_id="user-a",
                session_id=sid,
                exercise_id="ex-1",
                exercise_name="Squat",
                set_number=j + 1,
                reps=5,
                weight_kg=100.0 + (10.0 if j == 9 else 0.0),
                logged_at=f"{d_str}T10:{j:02d}:00Z",
            )

    res = await client.get("/api/exercises/lifts")
    assert res.status_code == 200
    lifts = res.json()
    assert len(lifts) == 1
    assert len(lifts[0]["points"]) == 105
    assert lifts[0]["points"][0]["top_weight_kg"] == 110.0
    assert lifts[0]["points"][-1]["top_weight_kg"] == 110.0


@pytest.mark.asyncio
async def test_exercises_lifts_respects_local_midnight_for_400d_window(client, fake_db, monkeypatch):
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "Asia/Kolkata"})
    fake_db.table("exercises").insert({"id": "ex-1", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads"})
    # Two sessions: one on 2025-11-18 (exactly 399 days before 2026-12-22), one on 2026-12-22
    _add_session(fake_db, sid="s-edge", user_id="user-a", local_date="2025-11-18", start_iso="2025-11-18T10:00:00Z", end_iso="2025-11-18T10:30:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-edge", exercise_id="ex-1", exercise_name="Squat", reps=5, weight_kg=80.0, logged_at="2025-11-18T10:10:00Z")
    _add_session(fake_db, sid="s-now", user_id="user-a", local_date="2026-12-22", start_iso="2026-12-22T10:00:00Z", end_iso="2026-12-22T10:30:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-now", exercise_id="ex-1", exercise_name="Squat", reps=5, weight_kg=100.0, logged_at="2026-12-22T10:10:00Z")

    # 2026-12-22 23:59 IST -> window starts 2025-11-18 -> includes s-edge
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 18, 29, tzinfo=timezone.utc))
    r_before = await client.get("/api/exercises/lifts")
    assert [p["session_id"] for p in r_before.json()[0]["points"]] == ["s-edge", "s-now"]

    # 2026-12-23 00:01 IST -> window starts 2025-11-19 -> excludes s-edge
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 18, 31, tzinfo=timezone.utc))
    r_after = await client.get("/api/exercises/lifts")
    assert [p["session_id"] for p in r_after.json()[0]["points"]] == ["s-now"]


@pytest.mark.asyncio
async def test_workouts_stats_7_day_boundary_exact_edges(client, fake_db, monkeypatch):
    # Today: 2026-12-22. 6 days before = 2026-12-16 (counted); 7 days before = 2026-12-15 (not counted).
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert([
        {"id": "ex-in", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads"},
        {"id": "ex-out", "user_id": "user-a", "name": "Curl", "name_key": "curl", "muscle_group": "biceps"},
    ])

    _add_session(fake_db, sid="s-6d", user_id="user-a", local_date="2026-12-16", start_iso="2026-12-16T10:00:00Z", end_iso="2026-12-16T10:40:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-6d", exercise_id="ex-in", exercise_name="Squat", reps=10, weight_kg=100.0)

    _add_session(fake_db, sid="s-7d", user_id="user-a", local_date="2026-12-15", start_iso="2026-12-15T10:00:00Z", end_iso="2026-12-15T10:30:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-7d", exercise_id="ex-out", exercise_name="Curl", reps=12, weight_kg=15.0)

    res = await client.get("/api/workouts/stats?weeks=4")
    assert res.status_code == 200
    body = res.json()
    assert body["last_7_days"] == {"volume_kg": 1000.0, "sets": 1, "minutes": 40, "sessions": 1}
    muscles = {m["muscle_group"]: m["sets_7d"] for m in body["muscles"]}
    assert muscles == {"quads": 1}


@pytest.mark.asyncio
async def test_exercises_lifts_old_exercise_keeps_newest_point(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert([
        {"id": "ex-old", "user_id": "user-a", "name": "Old press", "name_key": "old press", "muscle_group": "shoulders"},
    ])

    _add_session(fake_db, sid="s-older", user_id="user-a", local_date="2025-01-10", start_iso="2025-01-10T10:00:00Z", end_iso="2025-01-10T10:30:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-older", exercise_id="ex-old", exercise_name="Old press", reps=8, weight_kg=40.0, logged_at="2025-01-10T10:10:00Z")

    _add_session(fake_db, sid="s-newer", user_id="user-a", local_date="2025-03-15", start_iso="2025-03-15T10:00:00Z", end_iso="2025-03-15T10:30:00Z")
    _add_set(fake_db, user_id="user-a", session_id="s-newer", exercise_id="ex-old", exercise_name="Old press", reps=6, weight_kg=47.5, logged_at="2025-03-15T10:10:00Z")

    res = await client.get("/api/exercises/lifts")
    assert res.status_code == 200
    lifts = res.json()
    assert len(lifts) == 1
    assert lifts[0]["points"] == [{
        "session_id": "s-newer",
        "local_date": "2025-03-15",
        "top_weight_kg": 47.5,
        "top_reps": 6,
    }]
