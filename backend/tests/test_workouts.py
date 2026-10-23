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
