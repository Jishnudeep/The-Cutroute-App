import time
from datetime import datetime
import pytest
from httpx import AsyncClient
from backend.services.dates import today_in


@pytest.mark.asyncio
async def test_end_to_end_workout_slice(client: AsyncClient):
    """End-to-end slice test simulating the complete user workflow."""
    tz_name = "Asia/Kolkata"
    headers = {"X-Timezone": tz_name}
    timestamp = int(time.time())

    # 1. Profile Bootstrap
    res = await client.get("/api/profiles/me", headers=headers)
    assert res.status_code == 200, res.text
    profile = res.json()
    assert profile["timezone"] == tz_name

    # 2. Create two catalog exercises
    ex1_payload = {
        "name": f"Slice Bench Press {timestamp}",
        "muscle_group": "chest",
        "equipment": "barbell",
    }
    res = await client.post("/api/exercises", json=ex1_payload, headers=headers)
    assert res.status_code in (200, 201), res.text
    ex1 = res.json()
    ex1_id = ex1["id"]

    ex2_payload = {
        "name": f"Slice Pull Up {timestamp}",
        "muscle_group": "lats",
        "equipment": "bodyweight",
    }
    res = await client.post("/api/exercises", json=ex2_payload, headers=headers)
    assert res.status_code in (200, 201), res.text
    ex2 = res.json()
    ex2_id = ex2["id"]

    # 3. Create a routine
    routine_payload = {
        "name": f"Slice Routine {timestamp}",
        "notes": "E2E verification routine",
        "exercises": [
            {
                "exercise_id": ex1_id,
                "sort_order": 1,
                "target_sets": 3,
                "target_reps_min": 8,
                "target_reps_max": 12,
                "start_weight_kg": 60.0,
            },
            {
                "exercise_id": ex2_id,
                "sort_order": 2,
                "target_sets": 3,
                "target_reps_min": 6,
                "target_reps_max": 10,
                "start_weight_kg": 0.0,
            },
        ],
    }
    res = await client.post("/api/routines", json=routine_payload, headers=headers)
    assert res.status_code in (200, 201), res.text
    routine = res.json()
    routine_id = routine["id"]

    # 4. Start workout
    workout_client_id = f"slice-workout-{timestamp}"
    res = await client.post(
        "/api/workouts/start",
        json={"client_id": workout_client_id, "routine_id": routine_id},
        headers=headers,
    )
    assert res.status_code in (200, 201), res.text
    session = res.json()
    session_id = session["id"]

    # 5. Log three sets (with duplicate resend for Set 1)
    set1_client_id = f"slice-set-1-{timestamp}"
    set1_data = {
        "client_id": set1_client_id,
        "exercise_id": ex1_id,
        "set_number": 1,
        "reps": 10,
        "weight_kg": 60.0,
        "completed": True,
    }
    res = await client.post(f"/api/workouts/{session_id}/sets", json=set1_data, headers=headers)
    assert res.status_code in (200, 201), res.text

    # Resend duplicate set 1 with identical client_id (Idempotency)
    res_dup = await client.post(f"/api/workouts/{session_id}/sets", json=set1_data, headers=headers)
    assert res_dup.status_code in (200, 201), res_dup.text

    # Set 2
    set2_client_id = f"slice-set-2-{timestamp}"
    set2_data = {
        "client_id": set2_client_id,
        "exercise_id": ex1_id,
        "set_number": 2,
        "reps": 8,
        "weight_kg": 62.5,
        "completed": True,
    }
    res = await client.post(f"/api/workouts/{session_id}/sets", json=set2_data, headers=headers)
    assert res.status_code in (200, 201), res.text

    # Set 3
    set3_client_id = f"slice-set-3-{timestamp}"
    set3_data = {
        "client_id": set3_client_id,
        "exercise_id": ex2_id,
        "set_number": 1,
        "reps": 8,
        "weight_kg": 0.0,
        "completed": True,
    }
    res = await client.post(f"/api/workouts/{session_id}/sets", json=set3_data, headers=headers)
    assert res.status_code in (200, 201), res.text

    # Verify active session has exactly 3 sets (not 4)
    res_active = await client.get("/api/workouts/active", headers=headers)
    assert res_active.status_code == 200, res_active.text
    active_data = res_active.json()
    logged_sets = active_data.get("sets", [])
    assert len(logged_sets) == 3, f"Expected 3 sets, got {len(logged_sets)}"

    # 6. Finish workout
    res = await client.put(f"/api/workouts/{session_id}/finish", headers=headers)
    assert res.status_code == 200, res.text
    finish_result = res.json()
    assert finish_result["sets_logged"] == 3
    assert finish_result["duration_minutes"] is not None
    muscles = set(finish_result["muscle_groups"])
    assert "chest" in muscles
    assert "lats" in muscles

    # 7. Post feedback
    res = await client.post(
        f"/api/workouts/{session_id}/feedback",
        json={"rpe": 8, "private_note": "Great session during slice test"},
        headers=headers,
    )
    assert res.status_code in (200, 201), res.text

    # 8. Read recovery
    res = await client.get("/api/workouts/recovery", headers=headers)
    assert res.status_code == 200, res.text
    recovery_list = res.json()
    assert len(recovery_list) == 16
    rec_by_muscle = {r["muscle_group"]: r["recovery_pct"] for r in recovery_list}
    assert rec_by_muscle["chest"] < 100.0
    assert rec_by_muscle["lats"] < 100.0
    assert rec_by_muscle["calves"] == 100.0

    # 9. Read calendar
    today_date = today_in(tz_name)
    month_str = today_date.strftime("%Y-%m")
    today_local = today_date.strftime("%Y-%m-%d")

    res = await client.get(f"/api/workouts/calendar?month={month_str}", headers=headers)
    assert res.status_code == 200, res.text
    calendar_dates = [d.split("T")[0] for d in res.json().get("dates", [])]
    assert today_local in calendar_dates

    # 10. Read previous for exercise 1
    res = await client.get(f"/api/exercises/{ex1_id}/previous", headers=headers)
    assert res.status_code == 200, res.text
    prev_data = res.json()
    assert prev_data is not None
    assert len(prev_data["sets"]) == 2

    # 11. Cleanup routine and exercises
    res_del_routine = await client.delete(f"/api/routines/{routine_id}", headers=headers)
    assert res_del_routine.status_code in (200, 204), res_del_routine.text

    res_del_ex1 = await client.delete(f"/api/exercises/{ex1_id}", headers=headers)
    assert res_del_ex1.status_code in (200, 204), res_del_ex1.text

    res_del_ex2 = await client.delete(f"/api/exercises/{ex2_id}", headers=headers)
    assert res_del_ex2.status_code in (200, 204), res_del_ex2.text
