import pytest


@pytest.mark.asyncio
async def test_create_and_get_routine_with_exercises(client, fake_db):
    # Setup exercises in catalog
    fake_db.table("exercises").insert([
        {
            "id": "e1",
            "user_id": "user-a",
            "name": "Barbell Squat",
            "name_key": "barbell squat",
            "muscle_group": "quads",
            "is_archived": False,
        },
        {
            "id": "e2",
            "user_id": "user-a",
            "name": "Romanian Deadlift",
            "name_key": "romanian deadlift",
            "muscle_group": "hamstrings",
            "is_archived": False,
        },
    ])

    payload = {
        "name": "Leg Day",
        "notes": "Heavy leg session",
        "exercises": [
            {
                "exercise_id": "e2",
                "sort_order": 2,
                "target_sets": 3,
                "target_reps_min": 8,
                "target_reps_max": 12,
                "start_weight_kg": 90.0,
            },
            {
                "exercise_id": "e1",
                "sort_order": 1,
                "target_sets": 4,
                "target_reps_min": 5,
                "target_reps_max": 8,
                "start_weight_kg": 120.0,
            },
        ],
    }

    create_res = await client.post("/api/routines", json=payload)
    assert create_res.status_code == 201
    created = create_res.json()
    assert created["name"] == "Leg Day"
    routine_id = created["id"]
    assert len(created["exercises"]) == 2
    # Verify sorted order
    assert created["exercises"][0]["exercise_id"] == "e1"
    assert created["exercises"][0]["name"] == "Barbell Squat"
    assert created["exercises"][0]["muscle_group"] == "quads"
    assert created["exercises"][1]["exercise_id"] == "e2"
    assert created["exercises"][1]["name"] == "Romanian Deadlift"
    assert created["exercises"][1]["muscle_group"] == "hamstrings"

    # GET /api/routines/{id}
    get_res = await client.get(f"/api/routines/{routine_id}")
    assert get_res.status_code == 200
    got = get_res.json()
    assert got["id"] == routine_id
    assert [e["sort_order"] for e in got["exercises"]] == [1, 2]

    # GET /api/routines
    list_res = await client.get("/api/routines")
    assert list_res.status_code == 200
    routines = list_res.json()
    assert len(routines) == 1
    assert routines[0]["id"] == routine_id


@pytest.mark.asyncio
async def test_update_routine_exercises_replacement_and_partial_update(client, fake_db):
    fake_db.table("exercises").insert([
        {"id": "e1", "user_id": "user-a", "name": "Bench Press", "name_key": "bench press", "muscle_group": "chest", "is_archived": False},
        {"id": "e2", "user_id": "user-a", "name": "Incline Dumbbell Press", "name_key": "incline dumbbell press", "muscle_group": "chest", "is_archived": False},
        {"id": "e3", "user_id": "user-a", "name": "Cable Flyes", "name_key": "cable flyes", "muscle_group": "chest", "is_archived": False},
    ])

    create_res = await client.post("/api/routines", json={
        "name": "Chest Day",
        "exercises": [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 3, "target_reps_min": 8, "target_reps_max": 12, "start_weight_kg": 80.0},
            {"exercise_id": "e2", "sort_order": 2, "target_sets": 3, "target_reps_min": 10, "target_reps_max": 12, "start_weight_kg": 28.0},
        ],
    })
    routine_id = create_res.json()["id"]

    # 1. Update with only name: keeps existing exercises
    put_name_res = await client.put(f"/api/routines/{routine_id}", json={"name": "Heavy Chest"})
    assert put_name_res.status_code == 200
    assert put_name_res.json()["name"] == "Heavy Chest"
    assert len(put_name_res.json()["exercises"]) == 2
    assert [e["exercise_id"] for e in put_name_res.json()["exercises"]] == ["e1", "e2"]

    # 2. Update with new exercise list: replaces atomically
    put_ex_res = await client.put(f"/api/routines/{routine_id}", json={
        "exercises": [
            {"exercise_id": "e3", "sort_order": 1, "target_sets": 4, "target_reps_min": 12, "target_reps_max": 15, "start_weight_kg": 15.0},
        ],
    })
    assert put_ex_res.status_code == 200
    updated = put_ex_res.json()
    assert len(updated["exercises"]) == 1
    assert updated["exercises"][0]["exercise_id"] == "e3"
    assert updated["exercises"][0]["name"] == "Cable Flyes"


@pytest.mark.asyncio
async def test_delete_exercise_in_routine_returns_409(client, fake_db):
    fake_db.table("exercises").insert([
        {"id": "e1", "user_id": "user-a", "name": "Deadlift", "name_key": "deadlift", "muscle_group": "back", "is_archived": False},
        {"id": "e2", "user_id": "user-a", "name": "Bicep Curl", "name_key": "bicep curl", "muscle_group": "biceps", "is_archived": False},
    ])

    await client.post("/api/routines", json={
        "name": "Pull Day",
        "exercises": [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 3, "target_reps_min": 5, "target_reps_max": 5, "start_weight_kg": 140.0},
        ],
    })

    # Deleting e1 (used in routine) returns 409 Conflict
    del_res1 = await client.delete("/api/exercises/e1")
    assert del_res1.status_code == 409

    # Deleting e2 (not in any routine) succeeds with 204
    del_res2 = await client.delete("/api/exercises/e2")
    assert del_res2.status_code == 204


@pytest.mark.asyncio
async def test_routine_target_sets_out_of_bounds_returns_422(client, fake_db):
    fake_db.table("exercises").insert([
        {"id": "e1", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads", "is_archived": False},
    ])
    res = await client.post("/api/routines", json={
        "name": "Crazy Routine",
        "exercises": [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 21, "target_reps_min": 5, "target_reps_max": 5},
        ],
    })
    assert res.status_code == 422


@pytest.mark.asyncio
async def test_routine_two_entries_same_exercise_stores_one_catalog_row(client, fake_db):
    fake_db.table("exercises").insert([
        {"id": "e1", "user_id": "user-a", "name": "Bench Press", "name_key": "bench press", "muscle_group": "chest", "is_archived": False},
    ])
    res = await client.post("/api/routines", json={
        "name": "Chest Special",
        "exercises": [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 3, "target_reps_min": 5, "target_reps_max": 5},
            {"exercise_id": "e1", "sort_order": 2, "target_sets": 2, "target_reps_min": 10, "target_reps_max": 12},
        ],
    })
    assert res.status_code == 201
    catalog_bench = [e for e in fake_db.tables.get("exercises", []) if e["id"] == "e1"]
    assert len(catalog_bench) == 1
