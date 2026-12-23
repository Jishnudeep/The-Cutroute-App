from datetime import datetime, timedelta, timezone
from unittest.mock import patch
import pytest

from backend.schemas.common import MuscleGroup
from backend.services.recovery_service import (
    BASE_RECOVERY_HOURS,
    calculate_recovery,
)


def test_calculate_recovery_chest_rpe_8():
    T = datetime(2026, 3, 1, 10, 0, 0, tzinfo=timezone.utc)
    # Chest base hours = 48, RPE 8 multiplier = 1.2 -> 57.6 hours
    effective_hours, full_recovery_at = calculate_recovery("chest", 8, T)
    assert effective_hours == 57.6
    assert full_recovery_at == T + timedelta(hours=57.6)


@pytest.mark.asyncio
async def test_feedback_on_in_progress_session_returns_409(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    s = (await client.post("/api/workouts/start", json={"client_id": "sess-in-prog"})).json()["id"]

    res = await client.post(f"/api/workouts/{s}/feedback", json={"rpe": 8, "private_note": "Felt good"})
    assert res.status_code == 409


@pytest.mark.asyncio
async def test_feedback_twice_returns_409(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-chest", "user_id": "user-a", "name": "Bench Press", "name_key": "bench press", "muscle_group": "chest",
    })
    s = (await client.post("/api/workouts/start", json={"client_id": "sess-fb-twice"})).json()["id"]
    await client.post(f"/api/workouts/{s}/sets", json={
        "client_id": "set-fb-1", "exercise_id": "ex-chest", "set_number": 1, "reps": 10, "weight_kg": 80.0
    })
    await client.put(f"/api/workouts/{s}/finish")

    # First feedback succeeds
    res1 = await client.post(f"/api/workouts/{s}/feedback", json={"rpe": 8, "private_note": "Secret thoughts"})
    assert res1.status_code in (200, 201)
    data1 = res1.json()
    assert data1["rpe"] == 8
    assert data1["affected_muscle_groups"] == ["chest"]
    # private_note is absent from response
    assert "private_note" not in data1

    # Second feedback returns 409
    res2 = await client.post(f"/api/workouts/{s}/feedback", json={"rpe": 7})
    assert res2.status_code == 409


@pytest.mark.asyncio
async def test_recovery_pct_and_muscles_derived_from_logged_sets(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("exercises").insert([
        {"id": "ex-quads", "user_id": "user-a", "name": "Leg Extension", "name_key": "leg extension", "muscle_group": "quads"},
        {"id": "ex-chest", "user_id": "user-a", "name": "Bench Press", "name_key": "bench press", "muscle_group": "chest"},
    ])

    T = datetime(2026, 3, 1, 10, 0, 0, tzinfo=timezone.utc)
    # Session with ONLY quads sets, ended at T
    fake_db.table("workout_sessions").insert({
        "id": "sess-quads",
        "user_id": "user-a",
        "start_time": (T - timedelta(hours=1)).isoformat(),
        "end_time": T.isoformat(),
        "status": "completed",
        "local_date": "2026-03-01",
    })
    fake_db.table("workout_sets_logged").insert([
        {"id": "s-q1", "user_id": "user-a", "session_id": "sess-quads", "exercise_id": "ex-quads", "exercise_name": "Leg Extension", "set_number": 1, "reps": 12, "weight_kg": 50.0, "completed": True},
    ])

    # Submit feedback with RPE 8
    res = await client.post("/api/workouts/sess-quads/feedback", json={"rpe": 8})
    assert res.status_code in (200, 201)
    assert res.json()["affected_muscle_groups"] == ["quads"]

    # When query recovery at T + 28.8h for chest (untrained): chest is 100%
    # Quads base = 72, RPE 8 = 72 * 1.2 = 86.4h
    time_later = T + timedelta(hours=28.8)
    with patch("backend.routers.workouts.datetime") as mock_dt:
        mock_dt.now.return_value = time_later
        mock_dt.fromisoformat.side_effect = datetime.fromisoformat
        rec_res = await client.get("/api/workouts/recovery")
        assert rec_res.status_code == 200
        rec_data = {r["muscle_group"]: r for r in rec_res.json()}

        # Untrained chest is 100%
        assert rec_data["chest"]["recovery_pct"] == 100.0

        # All 16 muscle keys are present
        assert len(rec_data) == 16


@pytest.mark.asyncio
async def test_recovery_at_half_time_is_50_percent(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-c", "user_id": "user-a", "name": "Push Up", "name_key": "push up", "muscle_group": "chest",
    })

    T = datetime(2026, 3, 1, 10, 0, 0, tzinfo=timezone.utc)
    fake_db.table("workout_sessions").insert({
        "id": "sess-c",
        "user_id": "user-a",
        "start_time": (T - timedelta(hours=1)).isoformat(),
        "end_time": T.isoformat(),
        "status": "completed",
        "local_date": "2026-03-01",
    })
    fake_db.table("workout_sets_logged").insert([
        {"id": "s-c1", "user_id": "user-a", "session_id": "sess-c", "exercise_id": "ex-c", "exercise_name": "Push Up", "set_number": 1, "reps": 20, "weight_kg": 0.0, "completed": True},
    ])

    # Chest base is 48. RPE 8 multiplier is 1.2. Effective hours = 57.6h.
    await client.post("/api/workouts/sess-c/feedback", json={"rpe": 8})

    # At T + 28.8h (exactly 57.6 / 2), recovery should be 50.0%
    half_time = T + timedelta(hours=28.8)
    with patch("backend.routers.workouts.datetime") as mock_dt:
        mock_dt.now.return_value = half_time
        mock_dt.fromisoformat.side_effect = datetime.fromisoformat
        rec_res = await client.get("/api/workouts/recovery")
        assert rec_res.status_code == 200
        rec_data = {r["muscle_group"]: r for r in rec_res.json()}
        assert rec_data["chest"]["recovery_pct"] == 50.0


@pytest.mark.asyncio
async def test_newer_session_replaces_recovery_clock(client, fake_db):
    fake_db.table("profiles").insert({"id": "user-a", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-b", "user_id": "user-a", "name": "Pull Up", "name_key": "pull up", "muscle_group": "back",
    })

    T1 = datetime(2026, 3, 1, 10, 0, 0, tzinfo=timezone.utc)
    fake_db.table("workout_sessions").insert({
        "id": "sess-1", "user_id": "user-a", "start_time": T1.isoformat(), "end_time": T1.isoformat(), "status": "completed", "local_date": "2026-03-01",
    })
    fake_db.table("workout_sets_logged").insert([
        {"id": "s-b1", "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex-b", "exercise_name": "Pull Up", "set_number": 1, "reps": 10, "weight_kg": 0.0, "completed": True},
    ])
    await client.post("/api/workouts/sess-1/feedback", json={"rpe": 7})

    # Session 2 on 2026-03-03 with RPE 9
    T2 = datetime(2026, 3, 3, 10, 0, 0, tzinfo=timezone.utc)
    fake_db.table("workout_sessions").insert({
        "id": "sess-2", "user_id": "user-a", "start_time": T2.isoformat(), "end_time": T2.isoformat(), "status": "completed", "local_date": "2026-03-03",
    })
    fake_db.table("workout_sets_logged").insert([
        {"id": "s-b2", "user_id": "user-a", "session_id": "sess-2", "exercise_id": "ex-b", "exercise_name": "Pull Up", "set_number": 1, "reps": 12, "weight_kg": 0.0, "completed": True},
    ])
    await client.post("/api/workouts/sess-2/feedback", json={"rpe": 9})

    # Verify recovery state row for back has session-2 and T2
    row = [r for r in fake_db.tables.get("muscle_recovery_state", []) if r.get("muscle_group") == "back"][0]
    assert row["last_session_id"] == "sess-2"
    assert row["last_rpe"] == 9
    assert row["last_trained_at"] == T2.isoformat()
