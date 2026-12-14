import json
from pathlib import Path
import pytest
from backend.schemas.common import MuscleGroup
from backend.services.exercise_names import name_key


def test_name_key_normalization():
    assert name_key("  Incline   DB   Press  ") == "incline db press"
    assert name_key("BENCH PRESS") == "bench press"
    assert name_key("Squat") == "squat"


def test_starter_exercises_json_validity():
    json_path = Path(__file__).parent.parent / "data" / "starter_exercises.json"
    assert json_path.exists(), f"{json_path} must exist"
    with open(json_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    assert 50 <= len(data) <= 80, f"Expected 50-80 exercises, found {len(data)}"
    groups_present = {item["muscle_group"] for item in data}
    all_groups = {g.value for g in MuscleGroup}
    assert groups_present == all_groups, f"Missing groups: {all_groups - groups_present}"


@pytest.mark.asyncio
async def test_post_exercise_idempotent(client):
    # Initial creation returns 201
    res1 = await client.post(
        "/api/exercises",
        json={
            "name": "Incline DB Press",
            "muscle_group": "chest",
            "equipment": "dumbbell",
        },
    )
    assert res1.status_code == 201
    data1 = res1.json()
    assert data1["name"] == "Incline DB Press"
    assert data1["muscle_group"] == "chest"
    assert "id" in data1

    # Posting same exercise with different casing/whitespace returns 200 and same row
    res2 = await client.post(
        "/api/exercises",
        json={
            "name": "  incline  db  press ",
            "muscle_group": "chest",
        },
    )
    assert res2.status_code == 200
    data2 = res2.json()
    assert data2["id"] == data1["id"]


@pytest.mark.asyncio
async def test_get_exercises_query_and_archive(client, fake_db):
    fake_db.table("exercises").insert([
        {
            "id": "e1",
            "user_id": "user-a",
            "name": "Bench Press",
            "name_key": "bench press",
            "muscle_group": "chest",
            "is_archived": False,
        },
        {
            "id": "e2",
            "user_id": "user-a",
            "name": "Overhead Press",
            "name_key": "overhead press",
            "muscle_group": "shoulders",
            "is_archived": False,
        },
        {
            "id": "e3",
            "user_id": "user-a",
            "name": "Leg Press",
            "name_key": "leg press",
            "muscle_group": "quads",
            "is_archived": True,
        },
        {
            "id": "e4",
            "user_id": "user-a",
            "name": "Barbell Squat",
            "name_key": "barbell squat",
            "muscle_group": "quads",
            "is_archived": False,
        },
    ])

    # Search with q=press, include_archived=False (default)
    res = await client.get("/api/exercises?q=press")
    assert res.status_code == 200
    names = [e["name"] for e in res.json()]
    assert set(names) == {"Bench Press", "Overhead Press"}
    assert "Leg Press" not in names  # archived hidden

    # include_archived=true includes Leg Press
    res_archived = await client.get("/api/exercises?q=press&include_archived=true")
    assert res_archived.status_code == 200
    names_archived = [e["name"] for e in res_archived.json()]
    assert "Leg Press" in names_archived


@pytest.mark.asyncio
async def test_invalid_muscle_group_returns_422(client):
    res = await client.post(
        "/api/exercises",
        json={"name": "Face Pull", "muscle_group": "rear delts"},
    )
    assert res.status_code == 422


@pytest.mark.asyncio
async def test_different_users_get_different_exercise_ids(client):
    from backend.dependencies import get_current_user
    from backend.main import app

    res_a = await client.post("/api/exercises", json={"name": "Squat", "muscle_group": "quads"})
    assert res_a.status_code == 201
    id_a = res_a.json()["id"]

    # Switch current_user to user-b
    app.dependency_overrides[get_current_user] = lambda: {"user_id": "user-b", "email": "userb@example.com"}
    res_b = await client.post("/api/exercises", json={"name": "Squat", "muscle_group": "quads"})
    assert res_b.status_code == 201
    id_b = res_b.json()["id"]

    assert id_a != id_b


@pytest.mark.asyncio
async def test_fresh_profile_seeds_starter_exercises(client, fake_db):
    # Calling GET /api/profiles/me for a new user bootstraps profile AND seeds exercises
    res = await client.get("/api/profiles/me")
    assert res.status_code == 200

    user_exercises = [
        e for e in fake_db.tables.get("exercises", []) if e.get("user_id") == "user-a"
    ]
    assert 50 <= len(user_exercises) <= 80
    keys = [e["name_key"] for e in user_exercises]
    assert len(keys) == len(set(keys)), "Starter exercise name_keys must be unique"

    # Second call does not duplicate
    res2 = await client.get("/api/profiles/me")
    assert res2.status_code == 200
    user_exercises_after = [
        e for e in fake_db.tables.get("exercises", []) if e.get("user_id") == "user-a"
    ]
    assert len(user_exercises_after) == len(user_exercises)


@pytest.mark.asyncio
async def test_delete_exercise_missing_another_user_and_second_delete_return_404(client, as_user, fake_db):
    as_user("user-a")
    ex_res = await client.post("/api/exercises", json={"name": "Custom Curl", "muscle_group": "biceps"})
    assert ex_res.status_code == 201
    ex_id = ex_res.json()["id"]

    # Missing exercise -> 404
    r_missing = await client.delete("/api/exercises/does-not-exist")
    assert r_missing.status_code == 404
    assert r_missing.json()["detail"] == "Exercise not found"

    # Another user's exercise -> 404, untouched
    as_user("user-b")
    r_other = await client.delete(f"/api/exercises/{ex_id}")
    assert r_other.status_code == 404
    assert r_other.json()["detail"] == "Exercise not found"
    assert len([e for e in fake_db.tables["exercises"] if e["id"] == ex_id]) == 1

    # Owner deletes -> 204, second delete -> 404
    as_user("user-a")
    r_del = await client.delete(f"/api/exercises/{ex_id}")
    assert r_del.status_code == 204
    assert [e for e in fake_db.tables["exercises"] if e["id"] == ex_id] == []

    r_second = await client.delete(f"/api/exercises/{ex_id}")
    assert r_second.status_code == 404
    assert r_second.json()["detail"] == "Exercise not found"
