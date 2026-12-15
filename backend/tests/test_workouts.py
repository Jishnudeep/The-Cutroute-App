import pytest
from datetime import datetime, timezone


@pytest.mark.asyncio
async def test_start_workout_idempotent_and_local_date(client, fake_db):
    # Setup profile with Asia/Kolkata timezone
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user@example.com",
        "timezone": "Asia/Kolkata",
    })

    # Start workout with start_time at 18:30:00Z on 2026-01-31
    # In Asia/Kolkata (+5:30), 18:30Z corresponds to 2026-02-01 00:00:00
    start_payload = {
        "client_id": "cid-session-1",
        "start_time": "2026-01-31T18:30:00Z",
    }
    res1 = await client.post("/api/workouts/start", json=start_payload)
    assert res1.status_code in (200, 201)
    data1 = res1.json()
    assert data1["client_id"] == "cid-session-1"
    assert data1["local_date"] == "2026-02-01"
    assert data1["status"] == "in_progress"
    session_id = data1["id"]

    # Start twice with same client_id returns 200 and identical session row
    res2 = await client.post("/api/workouts/start", json=start_payload)
    assert res2.status_code == 200
    data2 = res2.json()
    assert data2["id"] == session_id
    assert data2["local_date"] == "2026-02-01"

    # Only one session row in database
    sessions = [s for s in fake_db.tables.get("workout_sessions", []) if s.get("client_id") == "cid-session-1"]
    assert len(sessions) == 1


@pytest.mark.asyncio
async def test_calendar_month_filters_by_local_date(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user@example.com",
        "timezone": "Asia/Kolkata",
    })

    # Start workout on 2026-01-31T18:30:00Z -> local_date 2026-02-01
    await client.post("/api/workouts/start", json={
        "client_id": "cid-cal-1",
        "start_time": "2026-01-31T18:30:00Z",
    })

    # February calendar includes 2026-02-01
    cal_feb = await client.get("/api/workouts/calendar?month=2026-02")
    assert cal_feb.status_code == 200
    assert "2026-02-01" in cal_feb.json()["dates"]

    # January calendar does NOT include 2026-02-01
    cal_jan = await client.get("/api/workouts/calendar?month=2026-01")
    assert cal_jan.status_code == 200
    assert "2026-02-01" not in cal_jan.json()["dates"]


@pytest.mark.asyncio
async def test_log_set_idempotent_catalog_copy_and_bounds(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user@example.com",
        "timezone": "UTC",
    })
    # User's exercise
    fake_db.table("exercises").insert({
        "id": "ex-squat",
        "user_id": "user-a",
        "name": "Barbell Squat",
        "name_key": "barbell squat",
        "muscle_group": "quads",
    })
    # Another user's exercise
    fake_db.table("exercises").insert({
        "id": "ex-other",
        "user_id": "user-other",
        "name": "Leg Press",
        "name_key": "leg press",
        "muscle_group": "quads",
    })

    session_res = await client.post("/api/workouts/start", json={"client_id": "sess-sets-1"})
    session_id = session_res.json()["id"]

    # rest_seconds=3601 returns 422
    invalid_set = await client.post(f"/api/workouts/{session_id}/sets", json={
        "client_id": "set-cid-invalid",
        "exercise_id": "ex-squat",
        "set_number": 1,
        "reps": 10,
        "weight_kg": 100.0,
        "rest_seconds": 3601,
    })
    assert invalid_set.status_code == 422

    # A set for another user's exercise returns 404
    other_ex_set = await client.post(f"/api/workouts/{session_id}/sets", json={
        "client_id": "set-cid-other",
        "exercise_id": "ex-other",
        "set_number": 1,
        "reps": 10,
        "weight_kg": 100.0,
    })
    assert other_ex_set.status_code == 404

    # Valid set logging copies exercise_name from catalog
    valid_payload = {
        "client_id": "set-cid-1",
        "exercise_id": "ex-squat",
        "set_number": 1,
        "reps": 8,
        "weight_kg": 100.0,
        "rest_seconds": 90,
        "completed": True,
    }
    set_res1 = await client.post(f"/api/workouts/{session_id}/sets", json=valid_payload)
    assert set_res1.status_code in (200, 201)
    set_data1 = set_res1.json()
    assert set_data1["exercise_name"] == "Barbell Squat"
    assert set_data1["reps"] == 8
    assert set_data1["weight_kg"] == 100.0

    # Resending same set with same client_id yields one row and original values (200)
    set_res2 = await client.post(f"/api/workouts/{session_id}/sets", json=valid_payload)
    assert set_res2.status_code == 200
    set_data2 = set_res2.json()
    assert set_data2["id"] == set_data1["id"]

    all_sets = [s for s in fake_db.tables.get("workout_sets_logged", []) if s.get("client_id") == "set-cid-1"]
    assert len(all_sets) == 1


@pytest.mark.asyncio
async def test_log_set_after_finish_or_discard_returns_409(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-bench",
        "user_id": "user-a",
        "name": "Bench Press",
        "name_key": "bench press",
        "muscle_group": "chest",
    })

    # 1. Logging set after finish returns 409
    s1 = (await client.post("/api/workouts/start", json={"client_id": "sess-finish"})).json()["id"]
    await client.put(f"/api/workouts/{s1}/finish")
    res_after_finish = await client.post(f"/api/workouts/{s1}/sets", json={
        "client_id": "set-after-finish",
        "exercise_id": "ex-bench",
        "set_number": 1,
        "reps": 10,
        "weight_kg": 60.0,
    })
    assert res_after_finish.status_code == 409

    # 2. Discard (DELETE) then log set returns 409
    s2 = (await client.post("/api/workouts/start", json={"client_id": "sess-discard"})).json()["id"]
    del_res = await client.delete(f"/api/workouts/{s2}")
    assert del_res.status_code == 200

    res_after_discard = await client.post(f"/api/workouts/{s2}/sets", json={
        "client_id": "set-after-discard",
        "exercise_id": "ex-bench",
        "set_number": 1,
        "reps": 10,
        "weight_kg": 60.0,
    })
    assert res_after_discard.status_code == 409


@pytest.mark.asyncio
async def test_finish_workout_idempotent_zero_sets_and_refuses_cancel(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    s = (await client.post("/api/workouts/start", json={"client_id": "sess-finish-idemp"})).json()["id"]

    # Finish with zero sets returns sets_logged == 0, muscle_groups == [] and status 200
    fin1 = await client.put(f"/api/workouts/{s}/finish")
    assert fin1.status_code == 200
    data1 = fin1.json()
    assert data1["sets_logged"] == 0
    assert data1["muscle_groups"] == []
    assert data1["session"]["status"] == "completed"
    end_time_1 = data1["session"]["end_time"]
    assert end_time_1 is not None

    # Finishing twice returns equal payloads and does not change end_time
    fin2 = await client.put(f"/api/workouts/{s}/finish")
    assert fin2.status_code == 200
    data2 = fin2.json()
    assert data2 == data1
    assert data2["session"]["end_time"] == end_time_1

    # Attempting to delete (cancel) a completed session returns 409
    del_res = await client.delete(f"/api/workouts/{s}")
    assert del_res.status_code == 409


@pytest.mark.asyncio
async def test_active_workout_with_sets_and_finish(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-dl",
        "user_id": "user-a",
        "name": "Deadlift",
        "name_key": "deadlift",
        "muscle_group": "back",
    })

    # When no in_progress session, returns null
    act_none = await client.get("/api/workouts/active")
    assert act_none.status_code == 200
    assert act_none.json() is None

    # Start session
    s_id = (await client.post("/api/workouts/start", json={"client_id": "sess-active"})).json()["id"]

    # Log 2 sets
    await client.post(f"/api/workouts/{s_id}/sets", json={
        "client_id": "set-act-1", "exercise_id": "ex-dl", "set_number": 1, "reps": 5, "weight_kg": 140.0
    })
    await client.post(f"/api/workouts/{s_id}/sets", json={
        "client_id": "set-act-2", "exercise_id": "ex-dl", "set_number": 2, "reps": 5, "weight_kg": 140.0
    })

    # GET /api/workouts/active returns active session with embedded sets
    act_res = await client.get("/api/workouts/active")
    assert act_res.status_code == 200
    act_data = act_res.json()
    assert act_data["id"] == s_id
    assert len(act_data["sets"]) == 2
    assert act_data["sets"][0]["reps"] == 5

    # Finish workout -> active becomes null
    fin_res = await client.put(f"/api/workouts/{s_id}/finish")
    assert fin_res.status_code == 200
    assert fin_res.json()["sets_logged"] == 2
    assert fin_res.json()["muscle_groups"] == ["back"]

    act_after = await client.get("/api/workouts/active")
    assert act_after.status_code == 200
    assert act_after.json() is None


@pytest.mark.asyncio
async def test_exercise_previous_across_different_routines(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-squat",
        "user_id": "user-a",
        "name": "Barbell Squat",
        "name_key": "barbell squat",
        "muscle_group": "quads",
    })

    # Session 1 in Routine A on 2026-01-10
    fake_db.table("workout_sessions").insert({
        "id": "sess-1",
        "user_id": "user-a",
        "routine_id": "routine-a",
        "start_time": "2026-01-10T10:00:00Z",
        "end_time": "2026-01-10T11:00:00Z",
        "status": "completed",
        "local_date": "2026-01-10",
    })
    fake_db.table("workout_sets_logged").insert([
        {"id": "s1-1", "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex-squat", "exercise_name": "Barbell Squat", "set_number": 1, "reps": 5, "weight_kg": 100.0, "completed": True},
        {"id": "s1-2", "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex-squat", "exercise_name": "Barbell Squat", "set_number": 2, "reps": 5, "weight_kg": 100.0, "completed": True},
    ])

    # Session 2 in Routine B on 2026-01-15 (newer completed)
    fake_db.table("workout_sessions").insert({
        "id": "sess-2",
        "user_id": "user-a",
        "routine_id": "routine-b",
        "start_time": "2026-01-15T10:00:00Z",
        "end_time": "2026-01-15T11:00:00Z",
        "status": "completed",
        "local_date": "2026-01-15",
    })
    fake_db.table("workout_sets_logged").insert([
        {"id": "s2-1", "user_id": "user-a", "session_id": "sess-2", "exercise_id": "ex-squat", "exercise_name": "Barbell Squat", "set_number": 1, "reps": 5, "weight_kg": 105.0, "completed": True},
        {"id": "s2-2", "user_id": "user-a", "session_id": "sess-2", "exercise_id": "ex-squat", "exercise_name": "Barbell Squat", "set_number": 2, "reps": 5, "weight_kg": 105.0, "completed": True},
    ])

    prev_res = await client.get("/api/exercises/ex-squat/previous")
    assert prev_res.status_code == 200
    prev_data = prev_res.json()
    assert prev_data["local_date"] == "2026-01-15"
    assert len(prev_data["sets"]) == 2
    assert prev_data["sets"][0]["weight_kg"] == 105.0


@pytest.mark.asyncio
async def test_exercise_history_with_prs_and_limits(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-bench",
        "user_id": "user-a",
        "name": "Bench Press",
        "name_key": "bench press",
        "muscle_group": "chest",
    })

    # Date 1: 100kg x 1 -> 1RM 100 (PR)
    fake_db.table("workout_sessions").insert({
        "id": "sess-h1", "user_id": "user-a", "start_time": "2026-01-01T10:00:00Z", "status": "completed", "local_date": "2026-01-01",
    })
    fake_db.table("workout_sets_logged").insert([
        {"id": "sh1-1", "user_id": "user-a", "session_id": "sess-h1", "exercise_id": "ex-bench", "exercise_name": "Bench Press", "set_number": 1, "reps": 1, "weight_kg": 100.0, "completed": True},
    ])

    # Date 2: 90kg x 1 -> 1RM 90 (Not PR)
    fake_db.table("workout_sessions").insert({
        "id": "sess-h2", "user_id": "user-a", "start_time": "2026-01-05T10:00:00Z", "status": "completed", "local_date": "2026-01-05",
    })
    fake_db.table("workout_sets_logged").insert([
        {"id": "sh2-1", "user_id": "user-a", "session_id": "sess-h2", "exercise_id": "ex-bench", "exercise_name": "Bench Press", "set_number": 1, "reps": 1, "weight_kg": 90.0, "completed": True},
    ])

    # Date 3: 100kg x 5 -> 1RM 116.67 (PR)
    fake_db.table("workout_sessions").insert({
        "id": "sess-h3", "user_id": "user-a", "start_time": "2026-01-10T10:00:00Z", "status": "completed", "local_date": "2026-01-10",
    })
    fake_db.table("workout_sets_logged").insert([
        {"id": "sh3-1", "user_id": "user-a", "session_id": "sess-h3", "exercise_id": "ex-bench", "exercise_name": "Bench Press", "set_number": 1, "reps": 5, "weight_kg": 100.0, "completed": True},
    ])

    hist_res = await client.get("/api/exercises/ex-bench/history?limit=20")
    assert hist_res.status_code == 200
    points = hist_res.json()
    assert len(points) == 3
    assert points[0]["local_date"] == "2026-01-01"
    assert points[0]["is_pr"] is True
    assert points[1]["local_date"] == "2026-01-05"
    assert points[1]["is_pr"] is False
    assert points[2]["local_date"] == "2026-01-10"
    assert points[2]["is_pr"] is True
    assert points[2]["est_1rm_kg"] == 116.67


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "tz, fixed_utc, local_today_str, first_day_str, day_before_str, next_day_str",
    [
        (
            "Asia/Kolkata",
            datetime(2026, 3, 1, 20, 0, 0, tzinfo=timezone.utc),
            "2026-03-02",
            "2026-02-24",
            "2026-02-23",
            "2026-03-03",
        ),
        (
            "America/Los_Angeles",
            datetime(2026, 3, 2, 3, 0, 0, tzinfo=timezone.utc),
            "2026-03-01",
            "2026-02-23",
            "2026-02-22",
            "2026-03-02",
        ),
        (
            "UTC",
            datetime(2026, 3, 2, 3, 0, 0, tzinfo=timezone.utc),
            "2026-03-02",
            "2026-02-24",
            "2026-02-23",
            "2026-03-03",
        ),
    ],
)
async def test_workout_history_window_respects_timezone(
    client, fake_db, monkeypatch, tz, fixed_utc, local_today_str, first_day_str, day_before_str, next_day_str
):
    from backend.services import dates as dates_service

    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": tz})
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)

    for idx, day in enumerate([day_before_str, first_day_str, local_today_str, next_day_str]):
        fake_db.table("workout_sessions").insert({
            "id": f"sess-hist-{idx}",
            "user_id": "user-a",
            "start_time": f"{day}T10:00:00Z",
            "status": "completed",
            "local_date": day,
        })

    res = await client.get("/api/workouts/history?days=7")
    assert res.status_code == 200
    assert [s["local_date"] for s in res.json()] == [next_day_str, local_today_str, first_day_str]


@pytest.mark.asyncio
async def test_workout_history_days_bounds_1_to_365(client, fake_db, monkeypatch):
    from backend.services import dates as dates_service

    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 3, 2, 12, 0, 0, tzinfo=timezone.utc))

    fake_db.table("workout_sessions").insert([
        {"id": "s-yday", "user_id": "user-a", "start_time": "2026-03-01T10:00:00Z", "status": "completed", "local_date": "2026-03-01"},
        {"id": "s-today", "user_id": "user-a", "start_time": "2026-03-02T10:00:00Z", "status": "completed", "local_date": "2026-03-02"},
    ])

    assert (await client.get("/api/workouts/history?days=0")).status_code == 422
    assert (await client.get("/api/workouts/history?days=366")).status_code == 422

    r1 = await client.get("/api/workouts/history?days=1")
    assert r1.status_code == 200
    assert [s["local_date"] for s in r1.json()] == ["2026-03-02"]

    r365 = await client.get("/api/workouts/history?days=365")
    assert r365.status_code == 200
    assert len(r365.json()) == 2


@pytest.mark.asyncio
async def test_workout_calendar_uses_stored_local_dates_regardless_of_utc_clock(client, fake_db, monkeypatch):
    from backend.services import dates as dates_service

    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "Asia/Kolkata"})
    # Clock is 2026-03-31 20:00 UTC (2026-04-01 in Kolkata, still March in UTC)
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 3, 31, 20, 0, 0, tzinfo=timezone.utc))

    # Session at 2026-02-28T20:00:00Z -> local_date 2026-03-01
    await client.post("/api/workouts/start", json={"client_id": "cid-cal-mar", "start_time": "2026-02-28T20:00:00Z"})
    # Session at 2026-03-31T20:00:00Z -> local_date 2026-04-01
    await client.post("/api/workouts/start", json={"client_id": "cid-cal-apr", "start_time": "2026-03-31T20:00:00Z"})

    cal_mar = await client.get("/api/workouts/calendar?month=2026-03")
    assert cal_mar.status_code == 200
    assert cal_mar.json()["dates"] == ["2026-03-01"]

    cal_apr = await client.get("/api/workouts/calendar?month=2026-04")
    assert cal_apr.status_code == 200
    assert cal_apr.json()["dates"] == ["2026-04-01"]


@pytest.mark.asyncio
async def test_start_workout_concurrent_23505_race_returns_200_with_sets(client, fake_db, monkeypatch):
    from backend.tests.fakes import FakeQuery, FakeUniqueViolation

    fake_db.add_unique_constraint("workout_sessions", ("user_id", "client_id"))
    fake_db.add_unique_constraint("workout_sets_logged", ("user_id", "client_id"))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})

    raced_session_id = "sess-raced-1"
    concurrent_session = {
        "id": raced_session_id,
        "user_id": "user-a",
        "routine_id": None,
        "client_id": "cid-race-sess",
        "start_time": "2026-03-01T10:00:00+00:00",
        "status": "in_progress",
        "local_date": "2026-03-01",
    }
    concurrent_set = {
        "id": "set-raced-s1",
        "user_id": "user-a",
        "session_id": raced_session_id,
        "client_id": "cid-existing-set",
        "exercise_id": "ex-1",
        "exercise_name": "Bench Press",
        "set_number": 1,
        "reps": 8,
        "weight_kg": 80.0,
        "completed": True,
    }

    orig_table = fake_db.table

    class RaceTableProxy:
        def __init__(self, inner: FakeQuery):
            self._inner = inner

        def __getattr__(self, name):
            return getattr(self._inner, name)

        def insert(self, row_or_list):
            fake_db.tables.setdefault("workout_sessions", []).append(dict(concurrent_session))
            fake_db.tables.setdefault("workout_sets_logged", []).append(dict(concurrent_set))
            raise FakeUniqueViolation("duplicate key value violates unique constraint")

    def racing_table(name: str):
        q = orig_table(name)
        if name == "workout_sessions":
            return RaceTableProxy(q)
        return q

    monkeypatch.setattr(fake_db, "table", racing_table)

    res = await client.post("/api/workouts/start", json={"client_id": "cid-race-sess"})
    assert res.status_code == 200
    data = res.json()
    assert data["id"] == raced_session_id
    assert len(data["sets"]) == 1
    assert data["sets"][0]["id"] == "set-raced-s1"
    assert len(fake_db.tables["workout_sessions"]) == 1


@pytest.mark.asyncio
async def test_log_set_concurrent_23505_race_returns_200_same_id(client, fake_db, monkeypatch):
    from backend.tests.fakes import FakeQuery, FakeUniqueViolation

    fake_db.add_unique_constraint("workout_sessions", ("user_id", "client_id"))
    fake_db.add_unique_constraint("workout_sets_logged", ("user_id", "client_id"))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-squat", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads",
    })

    sess_id = (await client.post("/api/workouts/start", json={"client_id": "sess-set-race"})).json()["id"]

    concurrent_set = {
        "id": "set-winner-id",
        "user_id": "user-a",
        "session_id": sess_id,
        "client_id": "set-race-cid",
        "exercise_id": "ex-squat",
        "exercise_name": "Squat",
        "set_number": 1,
        "reps": 5,
        "weight_kg": 100.0,
        "rest_seconds": 90,
        "completed": True,
        "logged_at": "2026-03-01T10:05:00+00:00",
    }

    orig_table = fake_db.table

    class RaceTableProxy:
        def __init__(self, inner: FakeQuery):
            self._inner = inner

        def __getattr__(self, name):
            return getattr(self._inner, name)

        def insert(self, row_or_list):
            fake_db.tables.setdefault("workout_sets_logged", []).append(dict(concurrent_set))
            raise FakeUniqueViolation("duplicate key value violates unique constraint")

    def racing_table(name: str):
        q = orig_table(name)
        if name == "workout_sets_logged":
            return RaceTableProxy(q)
        return q

    monkeypatch.setattr(fake_db, "table", racing_table)

    res = await client.post(
        f"/api/workouts/{sess_id}/sets",
        json={
            "client_id": "set-race-cid",
            "exercise_id": "ex-squat",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 100.0,
            "rest_seconds": 90,
            "completed": True,
        },
    )
    assert res.status_code == 200
    assert res.json()["id"] == "set-winner-id"
    assert len(fake_db.tables["workout_sets_logged"]) == 1


@pytest.mark.asyncio
async def test_log_set_corrected_numbers_updates_row_and_keeps_logged_at(client, fake_db):
    fake_db.add_unique_constraint("workout_sessions", ("user_id", "client_id"))
    fake_db.add_unique_constraint("workout_sets_logged", ("user_id", "client_id"))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert([
        {"id": "ex-1", "user_id": "user-a", "name": "Bench Press", "name_key": "bench press", "muscle_group": "chest"},
        {"id": "ex-2", "user_id": "user-a", "name": "Incline Press", "name_key": "incline press", "muscle_group": "chest"},
    ])

    sess_id = (await client.post("/api/workouts/start", json={"client_id": "sess-correct"})).json()["id"]

    res1 = await client.post(
        f"/api/workouts/{sess_id}/sets",
        json={
            "client_id": "cid-correctable",
            "exercise_id": "ex-1",
            "set_number": 1,
            "reps": 8,
            "weight_kg": 80.0,
            "rest_seconds": 60,
            "completed": False,
        },
    )
    assert res1.status_code == 201
    original = res1.json()

    res2 = await client.post(
        f"/api/workouts/{sess_id}/sets",
        json={
            "client_id": "cid-correctable",
            "exercise_id": "ex-2",
            "set_number": 2,
            "reps": 10,
            "weight_kg": 85.0,
            "rest_seconds": 90,
            "completed": True,
        },
    )
    assert res2.status_code == 200
    updated = res2.json()
    assert updated["id"] == original["id"]
    assert updated["exercise_id"] == "ex-2"
    assert updated["exercise_name"] == "Incline Press"
    assert updated["set_number"] == 2
    assert updated["reps"] == 10
    assert updated["weight_kg"] == 85.0
    assert updated["rest_seconds"] == 90
    assert updated["completed"] is True
    assert updated["logged_at"] == original["logged_at"]
    assert len(fake_db.tables["workout_sets_logged"]) == 1


@pytest.mark.asyncio
async def test_log_set_same_client_id_in_another_session_returns_409(client, fake_db):
    fake_db.add_unique_constraint("workout_sessions", ("user_id", "client_id"))
    fake_db.add_unique_constraint("workout_sets_logged", ("user_id", "client_id"))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-1", "user_id": "user-a", "name": "Bench Press", "name_key": "bench press", "muscle_group": "chest",
    })

    s1 = (await client.post("/api/workouts/start", json={"client_id": "sess-1"})).json()["id"]
    await client.post(
        f"/api/workouts/{s1}/sets",
        json={"client_id": "shared-set-cid", "exercise_id": "ex-1", "set_number": 1, "reps": 8, "weight_kg": 60.0},
    )
    await client.put(f"/api/workouts/{s1}/finish")

    s2 = (await client.post("/api/workouts/start", json={"client_id": "sess-2"})).json()["id"]
    res_cross = await client.post(
        f"/api/workouts/{s2}/sets",
        json={"client_id": "shared-set-cid", "exercise_id": "ex-1", "set_number": 1, "reps": 10, "weight_kg": 70.0},
    )
    assert res_cross.status_code == 409
    assert res_cross.json()["detail"] == "That set belongs to another workout."
    # Original set in s1 untouched
    assert len(fake_db.tables["workout_sets_logged"]) == 1
    assert fake_db.tables["workout_sets_logged"][0]["session_id"] == s1
    assert fake_db.tables["workout_sets_logged"][0]["reps"] == 8


@pytest.mark.asyncio
async def test_log_set_after_finish_identical_returns_200_and_changed_returns_409(client, fake_db):
    fake_db.add_unique_constraint("workout_sessions", ("user_id", "client_id"))
    fake_db.add_unique_constraint("workout_sets_logged", ("user_id", "client_id"))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-1", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads",
    })

    s1 = (await client.post("/api/workouts/start", json={"client_id": "sess-fin-retry"})).json()["id"]
    payload = {
        "client_id": "set-before-finish",
        "exercise_id": "ex-1",
        "set_number": 1,
        "reps": 5,
        "weight_kg": 100.0,
        "rest_seconds": 90,
        "completed": True,
    }
    res1 = await client.post(f"/api/workouts/{s1}/sets", json=payload)
    assert res1.status_code == 201
    await client.put(f"/api/workouts/{s1}/finish")

    # Identical retry after finish -> 200 with stored row
    res_same = await client.post(f"/api/workouts/{s1}/sets", json=payload)
    assert res_same.status_code == 200
    assert res_same.json()["id"] == res1.json()["id"]

    # Changed values with same client_id after finish -> 409
    res_changed = await client.post(f"/api/workouts/{s1}/sets", json={**payload, "reps": 6})
    assert res_changed.status_code == 409


@pytest.mark.asyncio
async def test_log_set_after_finish_rounded_weight_matches_and_different_weight_returns_409(client, fake_db):
    fake_db.add_unique_constraint("workout_sessions", ("user_id", "client_id"))
    fake_db.add_unique_constraint("workout_sets_logged", ("user_id", "client_id"))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-1", "user_id": "user-a", "name": "Bench Press", "name_key": "bench press", "muscle_group": "chest",
    })
    fake_db.table("workout_sessions").insert({
        "id": "sess-rounded",
        "user_id": "user-a",
        "client_id": "cid-sess-rounded",
        "start_time": "2026-03-01T10:00:00+00:00",
        "end_time": "2026-03-01T11:00:00+00:00",
        "status": "completed",
        "local_date": "2026-03-01",
    })
    # Database numeric(5,1) stores 62.25 as 62.3
    fake_db.table("workout_sets_logged").insert([
        {
            "id": "set-rounded-1",
            "user_id": "user-a",
            "session_id": "sess-rounded",
            "client_id": "cid-set-rounded-1",
            "exercise_id": "ex-1",
            "exercise_name": "Bench Press",
            "set_number": 1,
            "reps": 8,
            "weight_kg": 62.3,
            "rest_seconds": 90,
            "completed": True,
        },
        {
            "id": "set-diff-1",
            "user_id": "user-a",
            "session_id": "sess-rounded",
            "client_id": "cid-set-diff-1",
            "exercise_id": "ex-1",
            "exercise_name": "Bench Press",
            "set_number": 2,
            "reps": 8,
            "weight_kg": 62.5,
            "rest_seconds": 90,
            "completed": True,
        },
    ])

    # Retrying with 62.25 when stored row is 62.3 -> treated as identical -> 200
    res_rounded = await client.post(
        "/api/workouts/sess-rounded/sets",
        json={
            "client_id": "cid-set-rounded-1",
            "exercise_id": "ex-1",
            "set_number": 1,
            "reps": 8,
            "weight_kg": 62.25,
            "rest_seconds": 90,
            "completed": True,
        },
    )
    assert res_rounded.status_code == 200
    assert res_rounded.json()["id"] == "set-rounded-1"

    # Retrying with 62.0 when stored row is 62.5 -> still different -> 409
    res_diff = await client.post(
        "/api/workouts/sess-rounded/sets",
        json={
            "client_id": "cid-set-diff-1",
            "exercise_id": "ex-1",
            "set_number": 2,
            "reps": 8,
            "weight_kg": 62.0,
            "rest_seconds": 90,
            "completed": True,
        },
    )
    assert res_diff.status_code == 409
