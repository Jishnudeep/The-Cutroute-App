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

    # Start and finish workout on 2026-01-31T18:30:00Z -> local_date 2026-02-01
    fake_db.table("exercises").insert({
        "id": "ex-cal",
        "user_id": "user-a",
        "name": "Squat",
        "name_key": "squat",
        "muscle_group": "quads",
    })
    sess = await client.post("/api/workouts/start", json={
        "client_id": "cid-cal-1",
        "start_time": "2026-01-31T18:30:00Z",
    })
    await client.post(f"/api/workouts/{sess.json()['id']}/sets", json={
        "client_id": "set-cal-1",
        "exercise_id": "ex-cal",
        "set_number": 1,
        "reps": 5,
        "weight_kg": 60.0,
        "completed": True,
    })
    await client.put(f"/api/workouts/{sess.json()['id']}/finish")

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

    # Discarding a completed workout with zero completed sets cancels it (returns 200)
    del_res = await client.delete(f"/api/workouts/{s}")
    assert del_res.status_code == 200
    assert del_res.json() == {"status": "cancelled"}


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
    assert points[0]["session_id"] == "sess-h1"
    assert points[0]["local_date"] == "2026-01-01"
    assert points[0]["is_pr"] is False
    assert points[0]["sets"] == [{"set_number": 1, "drop_index": 0, "reps": 1, "weight_kg": 100.0}]
    assert points[1]["session_id"] == "sess-h2"
    assert points[1]["local_date"] == "2026-01-05"
    assert points[1]["is_pr"] is False
    assert points[2]["session_id"] == "sess-h3"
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
        fake_db.table("workout_sets_logged").insert({
            "id": f"set-hist-{idx}",
            "user_id": "user-a",
            "session_id": f"sess-hist-{idx}",
            "exercise_id": "ex-hist",
            "exercise_name": "Squat",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 60.0,
            "completed": True,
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
    fake_db.table("workout_sets_logged").insert([
        {"id": "st-yday", "user_id": "user-a", "session_id": "s-yday", "exercise_id": "ex-b", "exercise_name": "Row", "set_number": 1, "reps": 8, "weight_kg": 50.0, "completed": True},
        {"id": "st-today", "user_id": "user-a", "session_id": "s-today", "exercise_id": "ex-b", "exercise_name": "Row", "set_number": 1, "reps": 8, "weight_kg": 50.0, "completed": True},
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
    fake_db.table("exercises").insert({
        "id": "ex-cal-tz", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads",
    })
    s_mar = await client.post("/api/workouts/start", json={"client_id": "cid-cal-mar", "start_time": "2026-02-28T20:00:00Z"})
    await client.post(f"/api/workouts/{s_mar.json()['id']}/sets", json={
        "client_id": "set-cal-mar", "exercise_id": "ex-cal-tz", "set_number": 1, "reps": 5, "weight_kg": 60.0, "completed": True,
    })
    await client.put(f"/api/workouts/{s_mar.json()['id']}/finish")
    # Session at 2026-03-31T20:00:00Z -> local_date 2026-04-01
    s_apr = await client.post("/api/workouts/start", json={"client_id": "cid-cal-apr", "start_time": "2026-03-31T20:00:00Z"})
    await client.post(f"/api/workouts/{s_apr.json()['id']}/sets", json={
        "client_id": "set-cal-apr", "exercise_id": "ex-cal-tz", "set_number": 1, "reps": 5, "weight_kg": 60.0, "completed": True,
    })
    await client.put(f"/api/workouts/{s_apr.json()['id']}/finish")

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


@pytest.mark.asyncio
async def test_workout_calendar_counts_completed_sessions_only(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("workout_sessions").insert([
        {
            "id": "cal-comp",
            "user_id": "user-a",
            "start_time": "2026-03-05T10:00:00Z",
            "end_time": "2026-03-05T11:00:00Z",
            "status": "completed",
            "local_date": "2026-03-05",
        },
        {
            "id": "cal-cancel",
            "user_id": "user-a",
            "start_time": "2026-03-06T10:00:00Z",
            "status": "cancelled",
            "local_date": "2026-03-06",
        },
        {
            "id": "cal-prog",
            "user_id": "user-a",
            "start_time": "2026-03-07T10:00:00Z",
            "status": "in_progress",
            "local_date": "2026-03-07",
        },
    ])
    fake_db.table("workout_sets_logged").insert({
        "id": "set-cal-comp",
        "user_id": "user-a",
        "session_id": "cal-comp",
        "exercise_id": "ex-cal",
        "exercise_name": "Squat",
        "set_number": 1,
        "reps": 5,
        "weight_kg": 80.0,
        "completed": True,
    })

    res = await client.get("/api/workouts/calendar?month=2026-03")
    assert res.status_code == 200
    assert res.json()["dates"] == ["2026-03-05"]


@pytest.mark.asyncio
async def test_workout_detail_full_shape_and_set_ordering(client, fake_db, caplog):
    import logging

    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("routines").insert({
        "id": "rt-push",
        "user_id": "user-a",
        "name": "Push Day A",
    })
    fake_db.table("exercises").insert([
        {"id": "ex-bench", "user_id": "user-a", "name": "Bench press", "name_key": "bench press", "muscle_group": "chest"},
        {"id": "ex-row", "user_id": "user-a", "name": "Barbell row", "name_key": "barbell row", "muscle_group": "back"},
    ])
    # Earlier completed session so ex-bench can be a record, ex-row is first time
    fake_db.table("workout_sessions").insert([
        {
            "id": "sess-prev",
            "user_id": "user-a",
            "routine_id": "rt-push",
            "start_time": "2026-12-10T10:00:00Z",
            "end_time": "2026-12-10T10:45:00Z",
            "status": "completed",
            "local_date": "2026-12-10",
        },
        {
            "id": "sess-det",
            "user_id": "user-a",
            "routine_id": "rt-push",
            "start_time": "2026-12-15T10:00:00Z",
            "end_time": "2026-12-15T11:02:00Z",
            "status": "completed",
            "local_date": "2026-12-15",
        },
    ])
    fake_db.table("workout_sets_logged").insert([
        {"id": "sp-1", "user_id": "user-a", "session_id": "sess-prev", "exercise_id": "ex-bench", "exercise_name": "Bench press", "set_number": 1, "reps": 8, "weight_kg": 70.0, "completed": True, "logged_at": "2026-12-10T10:10:00Z"},
        # Inserted out of order; include one row without logged_at (should sort last)
        {"id": "sd-nola", "user_id": "user-a", "session_id": "sess-det", "exercise_id": "ex-row", "exercise_name": "Barbell row", "set_number": 2, "reps": 10, "weight_kg": 60.0, "completed": True, "logged_at": None},
        {"id": "sd-2", "user_id": "user-a", "session_id": "sess-det", "exercise_id": "ex-row", "exercise_name": "Barbell row", "set_number": 1, "reps": 10, "weight_kg": 60.0, "completed": True, "logged_at": "2026-12-15T10:20:00Z"},
        {"id": "sd-1b", "user_id": "user-a", "session_id": "sess-det", "exercise_id": "ex-bench", "exercise_name": "Bench press", "set_number": 2, "reps": 8, "weight_kg": 80.0, "completed": True, "logged_at": "2026-12-15T10:10:00Z"},
        {"id": "sd-1a", "user_id": "user-a", "session_id": "sess-det", "exercise_id": "ex-bench", "exercise_name": "Bench press", "set_number": 1, "reps": 8, "weight_kg": 80.0, "completed": True, "logged_at": "2026-12-15T10:10:00Z"},
    ])
    secret_note = "PRIVATE-SENTINEL-SHOULDER-TWINGE-9876"
    fake_db.table("workout_feedback").insert({
        "id": "fb-det",
        "session_id": "sess-det",
        "user_id": "user-a",
        "rpe": 8,
        "rpe_descriptor": "Very Hard",
        "private_note": secret_note,
        "affected_muscle_groups": ["chest", "back"],
    })

    with caplog.at_level(logging.DEBUG):
        res = await client.get("/api/workouts/sess-det")

    assert res.status_code == 200
    body = res.json()
    assert body["id"] == "sess-det"
    assert body["routine_id"] == "rt-push"
    assert body["routine_name"] == "Push Day A"
    assert body["status"] == "completed"
    assert body["local_date"] == "2026-12-15"
    assert body["duration_minutes"] == 62
    assert body["effort"] == 8
    assert body["effort_label"] == "Very Hard"
    assert body["private_note"] == secret_note
    assert body["record_exercise_ids"] == ["ex-bench"]
    assert [s["id"] for s in body["sets"]] == ["sd-1a", "sd-1b", "sd-2", "sd-nola"]
    assert secret_note not in caplog.text


@pytest.mark.asyncio
async def test_get_workout_detail_no_feedback_and_routine_edge_cases(client, fake_db):
    fake_db.table("routines").insert({
        "id": "rt-other",
        "user_id": "user-b",
        "name": "Secret User B Routine",
    })
    fake_db.table("workout_sessions").insert([
        {
            "id": "sess-no-rt",
            "user_id": "user-a",
            "routine_id": None,
            "start_time": "2026-12-15T10:00:00Z",
            "end_time": "2026-12-15T10:30:00Z",
            "status": "completed",
            "local_date": "2026-12-15",
        },
        {
            "id": "sess-del-rt",
            "user_id": "user-a",
            "routine_id": "rt-deleted",
            "start_time": "2026-12-16T10:00:00Z",
            "end_time": "2026-12-16T10:30:00Z",
            "status": "completed",
            "local_date": "2026-12-16",
        },
        {
            "id": "sess-other-rt",
            "user_id": "user-a",
            "routine_id": "rt-other",
            "start_time": "2026-12-17T10:00:00Z",
            "end_time": "2026-12-17T10:30:00Z",
            "status": "completed",
            "local_date": "2026-12-17",
        },
    ])

    for sid in ("sess-no-rt", "sess-del-rt", "sess-other-rt"):
        res = await client.get(f"/api/workouts/{sid}")
        assert res.status_code == 200
        body = res.json()
        assert body["routine_name"] is None
        assert body["effort"] is None
        assert body["effort_label"] is None
        assert body["private_note"] is None
        assert body["record_exercise_ids"] == []


@pytest.mark.asyncio
async def test_get_workout_detail_owner_only_and_hides_other_users_rows(client, as_user, fake_db):
    fake_db.table("workout_sessions").insert({
        "id": "sess-a-only",
        "user_id": "user-a",
        "start_time": "2026-12-15T10:00:00Z",
        "end_time": "2026-12-15T10:30:00Z",
        "status": "completed",
        "local_date": "2026-12-15",
    })
    # Another user's set and feedback attached to the same session_id must never appear
    fake_db.table("workout_sets_logged").insert({
        "id": "set-b-leak",
        "user_id": "user-b",
        "session_id": "sess-a-only",
        "exercise_id": "ex-b",
        "exercise_name": "User B Lift",
        "set_number": 1,
        "reps": 5,
        "weight_kg": 100.0,
    })
    fake_db.table("workout_feedback").insert({
        "id": "fb-b-leak",
        "session_id": "sess-a-only",
        "user_id": "user-b",
        "rpe": 9,
        "rpe_descriptor": "Max Effort",
        "private_note": "User B private note",
    })

    as_user("user-a")
    res_a = await client.get("/api/workouts/sess-a-only")
    assert res_a.status_code == 200
    body_a = res_a.json()
    assert body_a["sets"] == []
    assert body_a["effort"] is None
    assert body_a["effort_label"] is None
    assert body_a["private_note"] is None

    # Unknown id and another user's id return identical 404
    res_missing = await client.get("/api/workouts/does-not-exist")
    assert res_missing.status_code == 404
    assert res_missing.json()["detail"] == "Workout not found"

    as_user("user-b")
    res_other = await client.get("/api/workouts/sess-a-only")
    assert res_other.status_code == 404
    assert res_other.json()["detail"] == "Workout not found"


@pytest.mark.asyncio
async def test_get_workout_detail_record_rules(client, fake_db):
    def add_session(sid: str, start: str, status: str, sets: list[tuple[str, str, int, float]]):
        fake_db.table("workout_sessions").insert({
            "id": sid,
            "user_id": "user-a",
            "start_time": start,
            "end_time": start if status == "completed" else None,
            "status": status,
            "local_date": start[:10],
        })
        for i, (ex_id, ex_name, reps, wt) in enumerate(sets, start=1):
            fake_db.table("workout_sets_logged").insert({
                "id": f"{sid}-{i}",
                "user_id": "user-a",
                "session_id": sid,
                "exercise_id": ex_id,
                "exercise_name": ex_name,
                "set_number": i,
                "reps": reps,
                "weight_kg": wt,
                "completed": True,
                "logged_at": start,
            })

    # Cancelled session before s1 must be ignored
    add_session("s-cancel", "2026-12-01T10:00:00Z", "cancelled", [("ex-1", "Bench", 5, 50.0)])
    # s1: first completed -> no records (even for 0 kg exercise)
    add_session("s1", "2026-12-02T10:00:00Z", "completed", [("ex-1", "Bench", 5, 100.0), ("ex-bw", "Pull up", 10, 0.0)])
    # s2: ex-1 beaten (105x5), ex-bw equalled (0kg x 12 -> both 1RM 0.0)
    add_session("s2", "2026-12-03T10:00:00Z", "completed", [("ex-1", "Bench", 5, 105.0), ("ex-bw", "Pull up", 12, 0.0)])
    # s3: ex-1 equalled, ex-bw beaten with 5kg added
    add_session("s3", "2026-12-04T10:00:00Z", "completed", [("ex-1", "Bench", 5, 105.0), ("ex-bw", "Pull up", 10, 5.0)])
    # s4: ex-1 lower, ex-bw even higher (must not erase s2/s3 records)
    add_session("s4", "2026-12-05T10:00:00Z", "completed", [("ex-1", "Bench", 5, 90.0), ("ex-bw", "Pull up", 10, 10.0)])
    # s-prog: in_progress beating everything -> no records
    add_session("s-prog", "2026-12-06T10:00:00Z", "in_progress", [("ex-1", "Bench", 5, 200.0)])

    assert (await client.get("/api/workouts/s1")).json()["record_exercise_ids"] == []
    assert (await client.get("/api/workouts/s2")).json()["record_exercise_ids"] == ["ex-1"]
    assert (await client.get("/api/workouts/s3")).json()["record_exercise_ids"] == ["ex-bw"]
    assert (await client.get("/api/workouts/s4")).json()["record_exercise_ids"] == ["ex-bw"]
    assert (await client.get("/api/workouts/s-cancel")).json()["record_exercise_ids"] == []
    assert (await client.get("/api/workouts/s-prog")).json()["record_exercise_ids"] == []


@pytest.mark.asyncio
async def test_workout_detail_route_does_not_shadow_static_routes(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    assert (await client.get("/api/workouts/active")).status_code == 200
    assert (await client.get("/api/workouts/calendar?month=2026-12")).status_code == 200
    assert (await client.get("/api/workouts/history")).status_code == 200
    assert (await client.get("/api/workouts/recovery")).status_code == 200


@pytest.mark.asyncio
async def test_workout_history_includes_routine_names_in_single_query(client, fake_db, monkeypatch):
    from backend.services import dates as dates_service

    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 15, 12, 0, 0, tzinfo=timezone.utc))
    fake_db.table("routines").insert([
        {"id": "rt-1", "user_id": "user-a", "name": "Push"},
        {"id": "rt-2", "user_id": "user-a", "name": "Pull"},
        {"id": "rt-other", "user_id": "user-b", "name": "Not Yours"},
    ])
    fake_db.table("workout_sessions").insert([
        {"id": "h1", "user_id": "user-a", "routine_id": "rt-1", "start_time": "2026-12-15T10:00:00Z", "end_time": "2026-12-15T11:00:00Z", "status": "completed", "local_date": "2026-12-15"},
        {"id": "h2", "user_id": "user-a", "routine_id": "rt-2", "start_time": "2026-12-14T10:00:00Z", "end_time": "2026-12-14T11:00:00Z", "status": "completed", "local_date": "2026-12-14"},
        {"id": "h3", "user_id": "user-a", "routine_id": "rt-gone", "start_time": "2026-12-13T10:00:00Z", "status": "completed", "local_date": "2026-12-13"},
        {"id": "h4", "user_id": "user-a", "routine_id": "rt-other", "start_time": "2026-12-12T10:00:00Z", "status": "completed", "local_date": "2026-12-12"},
        {"id": "h5", "user_id": "user-a", "routine_id": None, "start_time": "2026-12-11T10:00:00Z", "status": "completed", "local_date": "2026-12-11"},
    ])
    fake_db.table("workout_sets_logged").insert([
        {
            "id": f"set-{sid}",
            "user_id": "user-a",
            "session_id": sid,
            "exercise_id": "ex-h",
            "exercise_name": "Squat",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 80.0,
            "completed": True,
        }
        for sid in ("h1", "h2", "h3", "h4", "h5")
    ])
    fake_db.select_history.clear()

    res = await client.get("/api/workouts/history?days=30")
    assert res.status_code == 200
    by_id = {r["id"]: r["routine_name"] for r in res.json()}
    assert by_id == {
        "h1": "Push",
        "h2": "Pull",
        "h3": None,
        "h4": None,
        "h5": None,
    }
    routine_queries = [q for q in fake_db.select_history if q[0] == "routines"]
    assert len(routine_queries) == 1


@pytest.mark.asyncio
async def test_exercise_history_same_day_order_set_order_and_limit_500(client, fake_db):
    fake_db.table("exercises").insert({
        "id": "ex-sq", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads",
    })
    fake_db.table("workout_sessions").insert([
        {"id": "s-pm", "user_id": "user-a", "start_time": "2026-12-15T18:00:00Z", "status": "completed", "local_date": "2026-12-15"},
        {"id": "s-am", "user_id": "user-a", "start_time": "2026-12-15T08:00:00Z", "status": "completed", "local_date": "2026-12-15"},
    ])
    fake_db.table("workout_sets_logged").insert([
        {"id": "sa-2", "user_id": "user-a", "session_id": "s-am", "exercise_id": "ex-sq", "exercise_name": "Squat", "set_number": 2, "reps": 5, "weight_kg": 100.0, "logged_at": "2026-12-15T08:15:00Z"},
        {"id": "sa-1", "user_id": "user-a", "session_id": "s-am", "exercise_id": "ex-sq", "exercise_name": "Squat", "set_number": 1, "reps": 5, "weight_kg": 95.0, "logged_at": "2026-12-15T08:10:00Z"},
        {"id": "sp-1", "user_id": "user-a", "session_id": "s-pm", "exercise_id": "ex-sq", "exercise_name": "Squat", "set_number": 1, "reps": 5, "weight_kg": 110.0, "logged_at": "2026-12-15T18:10:00Z"},
    ])

    res = await client.get("/api/exercises/ex-sq/history?limit=500")
    assert res.status_code == 200
    pts = res.json()
    assert [p["session_id"] for p in pts] == ["s-am", "s-pm"]
    assert [p["is_pr"] for p in pts] == [False, True]
    assert pts[0]["sets"] == [
        {"set_number": 1, "drop_index": 0, "reps": 5, "weight_kg": 95.0},
        {"set_number": 2, "drop_index": 0, "reps": 5, "weight_kg": 100.0},
    ]

    assert (await client.get("/api/exercises/ex-sq/history?limit=501")).status_code == 422


@pytest.mark.asyncio
async def test_exercise_history_and_previous_over_1000_sets(client, fake_db):
    from datetime import timedelta

    fake_db.table("exercises").insert({
        "id": "ex-many", "user_id": "user-a", "name": "Bench", "name_key": "bench", "muscle_group": "chest",
    })
    base = datetime(2025, 1, 1, 10, 0, 0, tzinfo=timezone.utc)
    sessions = []
    sets = []
    # 335 sessions * 3 sets = 1005 sets (> 1000 row cap)
    for i in range(335):
        sid = f"many-{i:03d}"
        dt = base + timedelta(days=i)
        sessions.append({
            "id": sid,
            "user_id": "user-a",
            "start_time": dt.isoformat(),
            "end_time": (dt + timedelta(hours=1)).isoformat(),
            "status": "completed",
            "local_date": dt.date().isoformat(),
        })
        for s_num in range(1, 4):
            sets.append({
                "id": f"{sid}-s{s_num}",
                "user_id": "user-a",
                "session_id": sid,
                "exercise_id": "ex-many",
                "exercise_name": "Bench",
                "set_number": s_num,
                "reps": 8,
                "weight_kg": 50.0 + i * 0.5,
                "completed": True,
                "logged_at": (dt + timedelta(minutes=s_num)).isoformat(),
            })
    fake_db.table("workout_sessions").insert(sessions)
    fake_db.table("workout_sets_logged").insert(sets)

    # /history with limit=500 must include the newest session (many-334),
    # drop the partially-returned oldest session (many-001 only gets 1 set out of 1000 rows),
    # and every returned session must have all 3 sets.
    hist_res = await client.get("/api/exercises/ex-many/history?limit=500")
    assert hist_res.status_code == 200
    pts = hist_res.json()
    assert pts[-1]["session_id"] == "many-334"
    assert pts[0]["session_id"] == "many-002"
    assert all(len(p["sets"]) == 3 for p in pts)

    # /previous must also return the newest session (many-334)
    prev_res = await client.get("/api/exercises/ex-many/previous")
    assert prev_res.status_code == 200
    prev = prev_res.json()
    assert prev["local_date"] == (base + timedelta(days=334)).date().isoformat()
    assert len(prev["sets"]) == 3
    assert prev["sets"][0]["weight_kg"] == 50.0 + 334 * 0.5


@pytest.mark.asyncio
async def test_workout_detail_records_page_past_1000_earlier_sets(client, fake_db):
    from datetime import timedelta

    base = datetime(2025, 1, 1, 10, 0, 0, tzinfo=timezone.utc)
    sessions = []
    sets = []

    # Very old session with a huge PR for ex-a (150 x 5) and moderate for ex-b (80 x 5).
    # This sits outside the newest 1000 earlier sets.
    old_dt = base
    sessions.append({
        "id": "s-old-best",
        "user_id": "user-a",
        "start_time": old_dt.isoformat(),
        "end_time": (old_dt + timedelta(hours=1)).isoformat(),
        "status": "completed",
        "local_date": old_dt.date().isoformat(),
    })
    sets.append({
        "id": "s-old-best-a",
        "user_id": "user-a",
        "session_id": "s-old-best",
        "exercise_id": "ex-a",
        "exercise_name": "Bench",
        "set_number": 1,
        "reps": 5,
        "weight_kg": 150.0,
        "completed": True,
        "logged_at": old_dt.isoformat(),
    })
    sets.append({
        "id": "s-old-best-b",
        "user_id": "user-a",
        "session_id": "s-old-best",
        "exercise_id": "ex-b",
        "exercise_name": "Row",
        "set_number": 1,
        "reps": 5,
        "weight_kg": 80.0,
        "completed": True,
        "logged_at": (old_dt + timedelta(minutes=1)).isoformat(),
    })

    # 260 newer completed sessions * 4 sets (2 ex-a, 2 ex-b) = 1040 newer sets
    for i in range(1, 261):
        sid = f"s-mid-{i:03d}"
        dt = base + timedelta(days=i)
        sessions.append({
            "id": sid,
            "user_id": "user-a",
            "start_time": dt.isoformat(),
            "end_time": (dt + timedelta(hours=1)).isoformat(),
            "status": "completed",
            "local_date": dt.date().isoformat(),
        })
        for s_num in (1, 2):
            sets.append({
                "id": f"{sid}-a{s_num}",
                "user_id": "user-a",
                "session_id": sid,
                "exercise_id": "ex-a",
                "exercise_name": "Bench",
                "set_number": s_num,
                "reps": 5,
                "weight_kg": 90.0,
                "completed": True,
                "logged_at": (dt + timedelta(minutes=s_num)).isoformat(),
            })
            sets.append({
                "id": f"{sid}-b{s_num}",
                "user_id": "user-a",
                "session_id": sid,
                "exercise_id": "ex-b",
                "exercise_name": "Row",
                "set_number": s_num,
                "reps": 5,
                "weight_kg": 60.0,
                "completed": True,
                "logged_at": (dt + timedelta(minutes=10 + s_num)).isoformat(),
            })

    # Today's session:
    # - ex-a lifts 120 x 5 (beats newest 1000 rows of 90x5, but does NOT beat old 150x5 -> NO record)
    # - ex-b lifts 100 x 5 (beats old 80x5 -> RECORD)
    today_dt = base + timedelta(days=300)
    sessions.append({
        "id": "s-today",
        "user_id": "user-a",
        "start_time": today_dt.isoformat(),
        "end_time": (today_dt + timedelta(hours=1)).isoformat(),
        "status": "completed",
        "local_date": today_dt.date().isoformat(),
    })
    sets.append({
        "id": "s-today-a",
        "user_id": "user-a",
        "session_id": "s-today",
        "exercise_id": "ex-a",
        "exercise_name": "Bench",
        "set_number": 1,
        "reps": 5,
        "weight_kg": 120.0,
        "completed": True,
        "logged_at": today_dt.isoformat(),
    })
    sets.append({
        "id": "s-today-b",
        "user_id": "user-a",
        "session_id": "s-today",
        "exercise_id": "ex-b",
        "exercise_name": "Row",
        "set_number": 1,
        "reps": 5,
        "weight_kg": 100.0,
        "completed": True,
        "logged_at": (today_dt + timedelta(minutes=1)).isoformat(),
    })

    fake_db.table("workout_sessions").insert(sessions)
    fake_db.table("workout_sets_logged").insert(sets)

    # Guard: ensure compute_record_exercise_ids never sends session_id in_(...) to workout_sets_logged
    orig_in = fake_db.table("workout_sets_logged").__class__.in_
    seen_filters: list[tuple[str, str, int]] = []

    def tracking_in(self, col, vals):
        seen_filters.append((self.table_name, col, len(list(vals))))
        return orig_in(self, col, vals)

    fake_db.table("workout_sets_logged").__class__.in_ = tracking_in
    try:
        res = await client.get("/api/workouts/s-today")
    finally:
        fake_db.table("workout_sets_logged").__class__.in_ = orig_in

    assert res.status_code == 200
    assert res.json()["record_exercise_ids"] == ["ex-b"]
    assert not any(
        table == "workout_sets_logged" and col == "session_id"
        for table, col, _ in seen_filters
    )


@pytest.mark.asyncio
async def test_workout_detail_records_page_completed_sessions_past_1000(client, fake_db):
    from datetime import timedelta

    base = datetime(2022, 1, 1, 10, 0, 0, tzinfo=timezone.utc)
    sessions = []
    # 1005 earlier completed sessions (so s-very-old sits outside the first 1000).
    for i in range(1005):
        sid = f"sc-{i:04d}"
        dt = base + timedelta(days=i)
        sessions.append({
            "id": sid,
            "user_id": "user-a",
            "start_time": dt.isoformat(),
            "end_time": (dt + timedelta(hours=1)).isoformat(),
            "status": "completed",
            "local_date": dt.date().isoformat(),
        })
    sessions.append({
        "id": "sc-today",
        "user_id": "user-a",
        "start_time": (base + timedelta(days=1010)).isoformat(),
        "end_time": (base + timedelta(days=1010, hours=1)).isoformat(),
        "status": "completed",
        "local_date": (base + timedelta(days=1010)).date().isoformat(),
    })
    fake_db.table("workout_sessions").insert(sessions)
    fake_db.table("workout_sets_logged").insert([
        {
            "id": "sc-old-set",
            "user_id": "user-a",
            "session_id": "sc-0000",
            "exercise_id": "ex-old",
            "exercise_name": "Squat",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 200.0,
            "completed": True,
            "logged_at": base.isoformat(),
        },
        {
            "id": "sc-today-set",
            "user_id": "user-a",
            "session_id": "sc-today",
            "exercise_id": "ex-old",
            "exercise_name": "Squat",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 150.0,
            "completed": True,
            "logged_at": (base + timedelta(days=1010)).isoformat(),
        },
        {
            "id": "sc-old-set-2",
            "user_id": "user-a",
            "session_id": "sc-0000",
            "exercise_id": "ex-win",
            "exercise_name": "Deadlift",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 100.0,
            "completed": True,
            "logged_at": base.isoformat(),
        },
        {
            "id": "sc-today-set-2",
            "user_id": "user-a",
            "session_id": "sc-today",
            "exercise_id": "ex-win",
            "exercise_name": "Deadlift",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 140.0,
            "completed": True,
            "logged_at": (base + timedelta(days=1010)).isoformat(),
        },
    ])

    res = await client.get("/api/workouts/sc-today")
    assert res.status_code == 200
    assert res.json()["record_exercise_ids"] == ["ex-win"]


@pytest.mark.asyncio
async def test_exercise_previous_orders_sets_by_set_number(client, fake_db):
    fake_db.table("exercises").insert({
        "id": "ex-ord", "user_id": "user-a", "name": "OHP", "name_key": "ohp", "muscle_group": "shoulders",
    })
    fake_db.table("workout_sessions").insert({
        "id": "s-ord",
        "user_id": "user-a",
        "start_time": "2026-12-15T10:00:00Z",
        "end_time": "2026-12-15T11:00:00Z",
        "status": "completed",
        "local_date": "2026-12-15",
    })
    # logged_at order is deliberately opposite to set_number order
    fake_db.table("workout_sets_logged").insert([
        {"id": "so-3", "user_id": "user-a", "session_id": "s-ord", "exercise_id": "ex-ord", "exercise_name": "OHP", "set_number": 3, "reps": 6, "weight_kg": 50.0, "logged_at": "2026-12-15T10:01:00Z"},
        {"id": "so-1", "user_id": "user-a", "session_id": "s-ord", "exercise_id": "ex-ord", "exercise_name": "OHP", "set_number": 1, "reps": 8, "weight_kg": 40.0, "logged_at": "2026-12-15T10:03:00Z"},
        {"id": "so-2", "user_id": "user-a", "session_id": "s-ord", "exercise_id": "ex-ord", "exercise_name": "OHP", "set_number": 2, "reps": 7, "weight_kg": 45.0, "logged_at": "2026-12-15T10:02:00Z"},
    ])

    res = await client.get("/api/exercises/ex-ord/previous")
    assert res.status_code == 200
    sets = res.json()["sets"]
    assert [s["set_number"] for s in sets] == [1, 2, 3]
    assert [s["weight_kg"] for s in sets] == [40.0, 45.0, 50.0]


@pytest.mark.asyncio
async def test_workout_history_month_filters_old_month_and_ignores_days(client, fake_db, monkeypatch):
    from backend.services import dates as dates_service

    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, 0, tzinfo=timezone.utc))
    fake_db.table("routines").insert([
        {"id": "rt-leg", "user_id": "user-a", "name": "Legs"},
    ])
    fake_db.table("workout_sessions").insert([
        {"id": "m-before", "user_id": "user-a", "start_time": "2024-10-31T23:59:00Z", "status": "completed", "local_date": "2024-10-31"},
        {"id": "m-first", "user_id": "user-a", "routine_id": "rt-leg", "start_time": "2024-11-01T08:00:00Z", "end_time": "2024-11-01T09:05:00Z", "status": "completed", "local_date": "2024-11-01"},
        {"id": "m-last", "user_id": "user-a", "start_time": "2024-11-30T20:00:00Z", "end_time": "2024-11-30T20:45:00Z", "status": "completed", "local_date": "2024-11-30"},
        {"id": "m-other-user", "user_id": "user-b", "start_time": "2024-11-15T10:00:00Z", "status": "completed", "local_date": "2024-11-15"},
        {"id": "m-after", "user_id": "user-a", "start_time": "2024-12-01T00:01:00Z", "status": "completed", "local_date": "2024-12-01"},
        {"id": "m-today", "user_id": "user-a", "start_time": "2026-12-22T09:00:00Z", "status": "completed", "local_date": "2026-12-22"},
    ])
    fake_db.table("workout_sets_logged").insert([
        {
            "id": f"set-{sid}",
            "user_id": "user-b" if sid == "m-other-user" else "user-a",
            "session_id": sid,
            "exercise_id": "ex-m",
            "exercise_name": "Squat",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 80.0,
            "completed": True,
        }
        for sid in ("m-before", "m-first", "m-last", "m-other-user", "m-after", "m-today")
    ])

    res = await client.get("/api/workouts/history?month=2024-11&days=7")
    assert res.status_code == 200
    body = res.json()
    assert [r["id"] for r in body] == ["m-last", "m-first"]
    assert body[1]["routine_name"] == "Legs"
    assert body[1]["duration_minutes"] == 65
    assert body[1]["sets"] == []
    assert body[0]["routine_name"] is None
    assert body[0]["duration_minutes"] == 45

    empty_res = await client.get("/api/workouts/history?month=2023-05")
    assert empty_res.status_code == 200
    assert empty_res.json() == []


@pytest.mark.asyncio
@pytest.mark.parametrize("bad_month", ["2026-13", "2026-00", "2026/11", "nov-2026", "2026-01-01"])
async def test_workout_history_month_invalid_returns_400(client, bad_month):
    res = await client.get(f"/api/workouts/history?month={bad_month}")
    assert res.status_code == 400


@pytest.mark.asyncio
async def test_workout_history_month_pages_over_1000_sessions(client, fake_db):
    from datetime import timedelta

    base = datetime(2025, 3, 1, 0, 0, 0, tzinfo=timezone.utc)
    rows = [
        {
            "id": f"sess-{i:04d}",
            "user_id": "user-a",
            "start_time": (base + timedelta(minutes=i)).isoformat(),
            "end_time": (base + timedelta(minutes=i + 30)).isoformat(),
            "status": "completed",
            "local_date": (base + timedelta(minutes=i)).date().isoformat(),
        }
        for i in range(1005)
    ]
    fake_db.table("workout_sessions").insert(rows)
    fake_db.table("workout_sets_logged").insert([
        {
            "id": f"set-{i:04d}",
            "user_id": "user-a",
            "session_id": f"sess-{i:04d}",
            "exercise_id": "ex-p",
            "exercise_name": "Curl",
            "set_number": 1,
            "reps": 10,
            "weight_kg": 10.0,
            "completed": True,
        }
        for i in range(1005)
    ])

    res = await client.get("/api/workouts/history?month=2025-03")
    assert res.status_code == 200
    body = res.json()
    assert len(body) == 1005
    assert body[0]["id"] == "sess-1004"
    assert body[-1]["id"] == "sess-0000"


@pytest.mark.asyncio
async def test_empty_and_real_workout_same_day_calendar_and_history(client, fake_db, monkeypatch):
    from backend.services import dates as dates_service

    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    monkeypatch.setattr(
        dates_service, "utc_now", lambda: datetime(2026, 3, 20, 12, 0, 0, tzinfo=timezone.utc)
    )
    fake_db.table("exercises").insert({
        "id": "ex-1",
        "user_id": "user-a",
        "name": "Squat",
        "name_key": "squat",
        "muscle_group": "quads",
    })
    fake_db.table("workout_sessions").insert([
        {
            "id": "s-real",
            "user_id": "user-a",
            "start_time": "2026-03-10T08:00:00Z",
            "end_time": "2026-03-10T09:00:00Z",
            "status": "completed",
            "local_date": "2026-03-10",
        },
        {
            "id": "s-empty-same-day",
            "user_id": "user-a",
            "start_time": "2026-03-10T10:00:00Z",
            "end_time": "2026-03-10T10:05:00Z",
            "status": "completed",
            "local_date": "2026-03-10",
        },
        {
            "id": "s-empty-only",
            "user_id": "user-a",
            "start_time": "2026-03-11T10:00:00Z",
            "end_time": "2026-03-11T10:05:00Z",
            "status": "completed",
            "local_date": "2026-03-11",
        },
        {
            "id": "s-running",
            "user_id": "user-a",
            "start_time": "2026-03-12T10:00:00Z",
            "status": "in_progress",
            "local_date": "2026-03-12",
        },
        {
            "id": "s-cancelled",
            "user_id": "user-a",
            "start_time": "2026-03-13T10:00:00Z",
            "status": "cancelled",
            "local_date": "2026-03-13",
        },
    ])
    fake_db.table("workout_sets_logged").insert({
        "id": "set-real-1",
        "user_id": "user-a",
        "session_id": "s-real",
        "exercise_id": "ex-1",
        "exercise_name": "Squat",
        "set_number": 1,
        "reps": 5,
        "weight_kg": 100.0,
        "completed": True,
    })

    cal_res = await client.get("/api/workouts/calendar?month=2026-03")
    assert cal_res.status_code == 200
    assert cal_res.json()["dates"] == ["2026-03-10"]

    hist_days = await client.get("/api/workouts/history?days=30")
    assert hist_days.status_code == 200
    assert [r["id"] for r in hist_days.json()] == ["s-cancelled", "s-running", "s-real"]

    hist_month = await client.get("/api/workouts/history?month=2026-03")
    assert hist_month.status_code == 200
    assert [r["id"] for r in hist_month.json()] == ["s-cancelled", "s-running", "s-real"]


@pytest.mark.asyncio
async def test_unticked_sets_only_workout_excluded_from_counts_and_recovery(client, fake_db, monkeypatch):
    from backend.services import dates as dates_service

    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    monkeypatch.setattr(
        dates_service, "utc_now", lambda: datetime(2026, 3, 20, 12, 0, 0, tzinfo=timezone.utc)
    )
    fake_db.table("exercises").insert({
        "id": "ex-chest",
        "user_id": "user-a",
        "name": "Bench Press",
        "name_key": "bench press",
        "muscle_group": "chest",
    })

    s_id = (await client.post("/api/workouts/start", json={
        "client_id": "cid-unticked",
        "start_time": "2026-03-15T10:00:00Z",
    })).json()["id"]
    await client.post(f"/api/workouts/{s_id}/sets", json={
        "client_id": "set-u1",
        "exercise_id": "ex-chest",
        "set_number": 1,
        "reps": 8,
        "weight_kg": 80.0,
        "completed": False,
    })

    # Finish reports 0 sets and no muscles
    fin = await client.put(f"/api/workouts/{s_id}/finish")
    assert fin.status_code == 200
    assert fin.json()["sets_logged"] == 0
    assert fin.json()["muscle_groups"] == []

    # Calendar and history exclude it
    cal = await client.get("/api/workouts/calendar?month=2026-03")
    assert cal.status_code == 200
    assert cal.json()["dates"] == []

    hist_days = await client.get("/api/workouts/history?days=30")
    assert hist_days.status_code == 200
    assert hist_days.json() == []

    hist_month = await client.get("/api/workouts/history?month=2026-03")
    assert hist_month.status_code == 200
    assert hist_month.json() == []

    # Feedback starts no recovery timer
    fb = await client.post(f"/api/workouts/{s_id}/feedback", json={"rpe": 8})
    assert fb.status_code in (200, 201)
    assert fb.json()["affected_muscle_groups"] == []
    assert fake_db.tables.get("muscle_recovery_state", []) == []

    # Can be discarded (marked cancelled, row kept)
    del_res = await client.delete(f"/api/workouts/{s_id}")
    assert del_res.status_code == 200
    row = next(r for r in fake_db.tables["workout_sessions"] if r["id"] == s_id)
    assert row["status"] == "cancelled"


@pytest.mark.asyncio
async def test_discard_workout_matrix(client, as_user, fake_db):
    fake_db.table("profiles").insert([
        {"id": "user-a", "timezone": "UTC"},
        {"id": "user-b", "timezone": "UTC"},
    ])
    fake_db.table("exercises").insert({
        "id": "ex-a",
        "user_id": "user-a",
        "name": "Row",
        "name_key": "row",
        "muscle_group": "back",
    })
    fake_db.table("workout_sessions").insert([
        {
            "id": "d-empty-comp",
            "user_id": "user-a",
            "start_time": "2026-03-01T10:00:00Z",
            "end_time": "2026-03-01T10:05:00Z",
            "status": "completed",
            "local_date": "2026-03-01",
        },
        {
            "id": "d-real-comp",
            "user_id": "user-a",
            "start_time": "2026-03-02T10:00:00Z",
            "end_time": "2026-03-02T10:45:00Z",
            "status": "completed",
            "local_date": "2026-03-02",
        },
        {
            "id": "d-other-user",
            "user_id": "user-b",
            "start_time": "2026-03-03T10:00:00Z",
            "end_time": "2026-03-03T10:05:00Z",
            "status": "completed",
            "local_date": "2026-03-03",
        },
        {
            "id": "d-running",
            "user_id": "user-a",
            "start_time": "2026-03-04T10:00:00Z",
            "status": "in_progress",
            "local_date": "2026-03-04",
        },
    ])
    fake_db.table("workout_sets_logged").insert([
        {
            "id": "set-d1",
            "user_id": "user-a",
            "session_id": "d-real-comp",
            "exercise_id": "ex-a",
            "exercise_name": "Row",
            "set_number": 1,
            "reps": 8,
            "weight_kg": 60.0,
            "completed": True,
        },
        {
            "id": "set-d2",
            "user_id": "user-a",
            "session_id": "d-real-comp",
            "exercise_id": "ex-a",
            "exercise_name": "Row",
            "set_number": 2,
            "reps": 8,
            "weight_kg": 60.0,
            "completed": False,
        },
    ])

    # 1. Empty completed -> 200 cancelled, row kept
    r_empty = await client.delete("/api/workouts/d-empty-comp")
    assert r_empty.status_code == 200
    assert r_empty.json() == {"status": "cancelled"}
    row_empty = next(r for r in fake_db.tables["workout_sessions"] if r["id"] == "d-empty-comp")
    assert row_empty["status"] == "cancelled"
    first_updated_at = row_empty["updated_at"]

    # 2. Second discard -> 200 and changes nothing
    r_empty_2 = await client.delete("/api/workouts/d-empty-comp")
    assert r_empty_2.status_code == 200
    assert r_empty_2.json() == {"status": "cancelled"}
    row_empty_after = next(r for r in fake_db.tables["workout_sessions"] if r["id"] == "d-empty-comp")
    assert row_empty_after["status"] == "cancelled"
    assert row_empty_after["updated_at"] == first_updated_at

    # 3. Completed with any completed set -> 409, unchanged
    r_real = await client.delete("/api/workouts/d-real-comp")
    assert r_real.status_code == 409
    row_real = next(r for r in fake_db.tables["workout_sessions"] if r["id"] == "d-real-comp")
    assert row_real["status"] == "completed"

    # 4. Another user's workout -> 404, unchanged
    r_other = await client.delete("/api/workouts/d-other-user")
    assert r_other.status_code == 404
    row_other = next(r for r in fake_db.tables["workout_sessions"] if r["id"] == "d-other-user")
    assert row_other["status"] == "completed"

    # 5. Running workout -> 200 cancelled
    r_run = await client.delete("/api/workouts/d-running")
    assert r_run.status_code == 200
    row_run = next(r for r in fake_db.tables["workout_sessions"] if r["id"] == "d-running")
    assert row_run["status"] == "cancelled"


@pytest.mark.asyncio
async def test_calendar_pages_over_1000_sets_in_month(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-p",
        "user_id": "user-a",
        "name": "Curl",
        "name_key": "curl",
        "muscle_group": "biceps",
    })
    fake_db.table("workout_sessions").insert([
        {
            "id": "p-day-1",
            "user_id": "user-a",
            "start_time": "2026-03-01T10:00:00Z",
            "end_time": "2026-03-01T11:00:00Z",
            "status": "completed",
            "local_date": "2026-03-01",
        },
        {
            "id": "p-day-10-empty",
            "user_id": "user-a",
            "start_time": "2026-03-10T10:00:00Z",
            "end_time": "2026-03-10T10:05:00Z",
            "status": "completed",
            "local_date": "2026-03-10",
        },
        {
            "id": "p-day-15-unticked",
            "user_id": "user-a",
            "start_time": "2026-03-15T10:00:00Z",
            "end_time": "2026-03-15T10:20:00Z",
            "status": "completed",
            "local_date": "2026-03-15",
        },
        {
            "id": "p-day-20",
            "user_id": "user-a",
            "start_time": "2026-03-20T10:00:00Z",
            "end_time": "2026-03-20T11:00:00Z",
            "status": "completed",
            "local_date": "2026-03-20",
        },
    ])
    sets = [
        {
            "id": f"set-a-{i:04d}",
            "user_id": "user-a",
            "session_id": "p-day-1",
            "exercise_id": "ex-p",
            "exercise_name": "Curl",
            "set_number": i + 1,
            "reps": 10,
            "weight_kg": 10.0,
            "completed": True,
        }
        for i in range(1004)
    ]
    sets.append({
        "id": "set-z-0001",
        "user_id": "user-a",
        "session_id": "p-day-20",
        "exercise_id": "ex-p",
        "exercise_name": "Curl",
        "set_number": 1,
        "reps": 10,
        "weight_kg": 12.0,
        "completed": True,
    })
    sets.append({
        "id": "set-m-unticked",
        "user_id": "user-a",
        "session_id": "p-day-15-unticked",
        "exercise_id": "ex-p",
        "exercise_name": "Curl",
        "set_number": 1,
        "reps": 10,
        "weight_kg": 12.0,
        "completed": False,
    })
    fake_db.table("workout_sets_logged").insert(sets)

    res = await client.get("/api/workouts/calendar?month=2026-03")
    assert res.status_code == 200
    assert res.json()["dates"] == ["2026-03-01", "2026-03-20"]


@pytest.mark.asyncio
async def test_calendar_sets_query_only_names_requested_month_sessions(client, fake_db, monkeypatch):
    from backend.tests.fakes import FakeQuery

    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("workout_sessions").insert([
        {
            "id": "feb-1",
            "user_id": "user-a",
            "start_time": "2026-02-20T10:00:00Z",
            "end_time": "2026-02-20T11:00:00Z",
            "status": "completed",
            "local_date": "2026-02-20",
        },
        {
            "id": "mar-counted",
            "user_id": "user-a",
            "start_time": "2026-03-05T10:00:00Z",
            "end_time": "2026-03-05T11:00:00Z",
            "status": "completed",
            "local_date": "2026-03-05",
        },
        {
            "id": "mar-empty",
            "user_id": "user-a",
            "start_time": "2026-03-06T10:00:00Z",
            "end_time": "2026-03-06T10:05:00Z",
            "status": "completed",
            "local_date": "2026-03-06",
        },
        {
            "id": "apr-1",
            "user_id": "user-a",
            "start_time": "2026-04-02T10:00:00Z",
            "end_time": "2026-04-02T11:00:00Z",
            "status": "completed",
            "local_date": "2026-04-02",
        },
        {
            "id": "may-active",
            "user_id": "user-a",
            "start_time": "2026-05-01T10:00:00Z",
            "status": "active",
            "local_date": "2026-05-01",
        },
    ])
    fake_db.table("workout_sets_logged").insert([
        {
            "id": "set-feb-1",
            "user_id": "user-a",
            "session_id": "feb-1",
            "exercise_id": "ex-1",
            "exercise_name": "Squat",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 100.0,
            "completed": True,
        },
        {
            "id": "set-mar-1",
            "user_id": "user-a",
            "session_id": "mar-counted",
            "exercise_id": "ex-1",
            "exercise_name": "Squat",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 102.5,
            "completed": True,
        },
        {
            "id": "set-apr-1",
            "user_id": "user-a",
            "session_id": "apr-1",
            "exercise_id": "ex-1",
            "exercise_name": "Squat",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 105.0,
            "completed": True,
        },
    ])

    orig_in = FakeQuery.in_
    set_session_batches: list[list[str]] = []

    def tracking_in(self, col, vals):
        val_list = list(vals)
        if self.table_name == "workout_sets_logged" and col == "session_id":
            set_session_batches.append([str(v) for v in val_list])
        return orig_in(self, col, val_list)

    monkeypatch.setattr(FakeQuery, "in_", tracking_in)
    fake_db.select_history.clear()

    res = await client.get("/api/workouts/calendar?month=2026-03")
    assert res.status_code == 200
    assert res.json()["dates"] == ["2026-03-05"]
    assert len(set_session_batches) == 1
    assert set(set_session_batches[0]) == {"mar-counted", "mar-empty"}

    # Month with no completed sessions issues no sets query.
    fake_db.select_history.clear()
    set_session_batches.clear()
    res_empty = await client.get("/api/workouts/calendar?month=2026-05")
    assert res_empty.status_code == 200
    assert res_empty.json()["dates"] == []
    assert [t for t, _ in fake_db.select_history if t == "workout_sets_logged"] == []
    assert set_session_batches == []


@pytest.mark.asyncio
async def test_workout_history_batches_250_sessions_in_three_batches(client, fake_db, monkeypatch):
    from datetime import timedelta
    from backend.tests.fakes import FakeQuery

    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    base = datetime(2026, 3, 1, 6, 0, 0, tzinfo=timezone.utc)
    sessions = []
    sets = []
    expected_counted: set[str] = set()
    all_completed_ids: set[str] = set()

    for i in range(250):
        sid = f"b-sess-{i:03d}"
        all_completed_ids.add(sid)
        day = (i % 28) + 1
        st = base + timedelta(days=i % 28, minutes=i)
        sessions.append({
            "id": sid,
            "user_id": "user-a",
            "start_time": st.isoformat(),
            "end_time": (st + timedelta(minutes=30)).isoformat(),
            "status": "completed",
            "local_date": f"2026-03-{day:02d}",
        })
        if i % 10 != 0:
            expected_counted.add(sid)
            sets.append({
                "id": f"b-set-{i:03d}",
                "user_id": "user-a",
                "session_id": sid,
                "exercise_id": "ex-1",
                "exercise_name": "Bench",
                "set_number": 1,
                "reps": 8,
                "weight_kg": 60.0,
                "completed": True,
            })

    fake_db.table("workout_sessions").insert(sessions)
    fake_db.table("workout_sets_logged").insert(sets)

    orig_in = FakeQuery.in_
    set_session_batches: list[list[str]] = []

    def tracking_in(self, col, vals):
        val_list = list(vals)
        if self.table_name == "workout_sets_logged" and col == "session_id":
            set_session_batches.append([str(v) for v in val_list])
        return orig_in(self, col, val_list)

    monkeypatch.setattr(FakeQuery, "in_", tracking_in)

    res = await client.get("/api/workouts/history?month=2026-03")
    assert res.status_code == 200
    returned_ids = {r["id"] for r in res.json()}
    assert returned_ids == expected_counted
    assert len(set_session_batches) == 3
    assert [len(b) for b in set_session_batches] == [100, 100, 50]
    flattened = [sid for batch in set_session_batches for sid in batch]
    assert len(flattened) == 250
    assert set(flattened) == all_completed_ids
