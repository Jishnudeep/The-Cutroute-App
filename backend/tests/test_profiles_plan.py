import pytest
from httpx import ASGITransport, AsyncClient
from backend.main import app


@pytest.mark.asyncio
async def test_update_profile_with_age_zero_returns_422(client):
    # Age must be between 18 and 100
    response = await client.put("/api/profiles/me", json={"age": 0})
    assert response.status_code == 422


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "missing_overrides, expected_detail",
    [
        (
            {"goal": None},
            "Add your goal to work out your daily targets.",
        ),
        (
            {"age": None, "height_cm": None},
            "Add your age and height to work out your daily targets.",
        ),
        (
            {"age": None, "height_cm": None, "weight_kg": None},
            "Add your age, height and weight to work out your daily targets.",
        ),
        (
            {
                "gender": None,
                "age": None,
                "height_cm": None,
                "weight_kg": None,
                "activity_level": None,
                "goal": None,
            },
            "Add your gender, age, height, weight, activity level and goal to work out your daily targets.",
        ),
    ],
)
async def test_calculate_plan_missing_required_fields_returns_400_plain_message(
    client, fake_db, missing_overrides, expected_detail
):
    row = {
        "id": "user-a",
        "email": "user-a@example.com",
        "gender": "male",
        "age": 30,
        "height_cm": 180.0,
        "weight_kg": 80.0,
        "activity_level": "moderately_active",
        "goal": "lose_fat",
        "onboarding_completed": True,
    }
    row.update(missing_overrides)
    fake_db.table("profiles").insert(row)

    response = await client.post("/api/profiles/me/calculate-plan")
    assert response.status_code == 400
    assert response.json()["detail"] == expected_detail


@pytest.mark.asyncio
async def test_calculate_plan_refused_returns_422_and_leaves_old_targets_unchanged(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user-a@example.com",
        "gender": "male",
        "age": 30,
        "height_cm": 180.0,
        "weight_kg": 80.0,
        "target_weight_kg": 59.0,  # BMI < 18.5 (min whole kg is 60)
        "activity_level": "moderately_active",
        "goal": "lose_fat",
        "maintenance_calories": 2759,
        "daily_calorie_target": 2209,
        "daily_protein_target_g": 160,
        "daily_carbs_target_g": 254,
        "daily_fat_target_g": 61,
        "onboarding_completed": True,
    })

    response = await client.post("/api/profiles/me/calculate-plan")
    assert response.status_code == 422
    assert (
        response.json()["detail"]
        == "That target weight is below the healthy range for your height. Choose 60 kg or more."
    )

    stored = fake_db.tables["profiles"][0]
    assert stored["maintenance_calories"] == 2759
    assert stored["daily_calorie_target"] == 2209
    assert stored["daily_protein_target_g"] == 160
    assert stored["daily_carbs_target_g"] == 254
    assert stored["daily_fat_target_g"] == 61

    # Smallest passing whole kg (60) is accepted
    await client.put("/api/profiles/me", json={"target_weight_kg": 60.0})
    ok_res = await client.post("/api/profiles/me/calculate-plan")
    assert ok_res.status_code == 200

    # Target at or above current weight with lose goal -> 422 and old targets kept
    prev_target = ok_res.json()["daily_calorie_target"]
    await client.put("/api/profiles/me", json={"target_weight_kg": 80.0})
    refused_res = await client.post("/api/profiles/me/calculate-plan")
    assert refused_res.status_code == 422
    assert (
        refused_res.json()["detail"]
        == "Your target weight needs to be lower than your current weight to lose weight."
    )
    assert fake_db.tables["profiles"][0]["daily_calorie_target"] == prev_target


@pytest.mark.asyncio
async def test_calculate_plan_maintenance_then_lose_fat_preserves_weekly_rate_and_gives_deficit(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user-a@example.com",
        "gender": "male",
        "age": 30,
        "height_cm": 180.0,
        "weight_kg": 80.0,
        "activity_level": "moderately_active",
        "goal": "maintenance",
        "weekly_rate_kg": 0.5,
        "onboarding_completed": True,
    })

    maint_res = await client.post("/api/profiles/me/calculate-plan")
    assert maint_res.status_code == 200
    maint_data = maint_res.json()
    assert maint_data["daily_calorie_target"] == maint_data["maintenance_calories"]
    assert maint_data["floor_applied"] is False
    assert maint_data["weekly_rate_kg"] == 0.5
    assert "floor_applied" not in fake_db.tables["profiles"][0]
    assert fake_db.tables["profiles"][0]["weekly_rate_kg"] == 0.5

    # Switch to lose_fat: weekly_rate_kg=0.5 was preserved, so a real deficit is produced
    await client.put("/api/profiles/me", json={"goal": "lose_fat"})
    lose_res = await client.post("/api/profiles/me/calculate-plan")
    assert lose_res.status_code == 200
    lose_data = lose_res.json()
    assert lose_data["daily_calorie_target"] < lose_data["maintenance_calories"]
    assert lose_data["daily_calorie_target"] == 2209
    assert lose_data["weekly_rate_kg"] == 0.5


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "gender, height_cm, weight_kg, expected_floor",
    [
        ("male", 165.0, 55.0, 1500),
        ("female", 150.0, 45.0, 1200),
    ],
)
async def test_calculate_plan_floor_applied_saves_floor_and_returns_true(
    client, fake_db, gender, height_cm, weight_kg, expected_floor
):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user-a@example.com",
        "gender": gender,
        "age": 25,
        "height_cm": height_cm,
        "weight_kg": weight_kg,
        "activity_level": "sedentary",
        "goal": "lose_fat",
        "weekly_rate_kg": 0.45,
        "onboarding_completed": True,
    })

    res = await client.post("/api/profiles/me/calculate-plan")
    assert res.status_code == 200
    data = res.json()
    assert data["daily_calorie_target"] == expected_floor
    assert data["floor_applied"] is True
    assert fake_db.tables["profiles"][0]["daily_calorie_target"] == expected_floor
    assert "floor_applied" not in fake_db.tables["profiles"][0]


@pytest.mark.asyncio
async def test_put_profile_weekly_rate_kg_bounds(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user-a@example.com",
        "onboarding_completed": True,
    })

    for bad_rate in (0.0, -0.2, 1.01):
        res = await client.put("/api/profiles/me", json={"weekly_rate_kg": bad_rate})
        assert res.status_code == 422

    for good_rate in (0.01, 0.5, 1.0, None):
        res = await client.put("/api/profiles/me", json={"weekly_rate_kg": good_rate})
        assert res.status_code == 200
        assert res.json()["weekly_rate_kg"] == good_rate


@pytest.mark.asyncio
async def test_put_profile_goal_null_clears_targets_and_leaves_other_user_untouched(client, fake_db):
    fake_db.table("profiles").insert([
        {
            "id": "user-a",
            "email": "a@example.com",
            "age": 30,
            "goal": "lose_fat",
            "maintenance_calories": 2500,
            "daily_calorie_target": 2000,
            "daily_protein_target_g": 150,
            "daily_carbs_target_g": 200,
            "daily_fat_target_g": 60,
            "onboarding_completed": True,
        },
        {
            "id": "user-b",
            "email": "b@example.com",
            "age": 28,
            "goal": "lose_fat",
            "maintenance_calories": 2400,
            "daily_calorie_target": 1900,
            "daily_protein_target_g": 140,
            "daily_carbs_target_g": 190,
            "daily_fat_target_g": 55,
            "onboarding_completed": True,
        },
    ])

    # Non-goal update leaves targets alone
    res_age = await client.put("/api/profiles/me", json={"age": 31})
    assert res_age.status_code == 200
    assert res_age.json()["daily_calorie_target"] == 2000

    # Explicit goal: null clears all five target columns
    res_clear = await client.put("/api/profiles/me", json={"goal": None})
    assert res_clear.status_code == 200
    cleared = res_clear.json()
    assert cleared["goal"] is None
    for col in (
        "maintenance_calories",
        "daily_calorie_target",
        "daily_protein_target_g",
        "daily_carbs_target_g",
        "daily_fat_target_g",
    ):
        assert cleared[col] is None
        assert fake_db.tables["profiles"][0][col] is None

    # User B is untouched
    user_b = fake_db.tables["profiles"][1]
    assert user_b["goal"] == "lose_fat"
    assert user_b["daily_calorie_target"] == 1900


@pytest.mark.asyncio
async def test_put_profile_empty_body_returns_422_without_db_call(client, fake_db, monkeypatch):
    def fail_table(name: str):
        raise AssertionError(f"Database should not be called on empty body (table={name})")

    monkeypatch.setattr(fake_db, "table", fail_table)

    res = await client.put("/api/profiles/me", json={})
    assert res.status_code == 422
    assert res.json()["detail"]


@pytest.mark.asyncio
async def test_put_and_calculate_plan_missing_profile_return_404(client, fake_db):
    res_put = await client.put("/api/profiles/me", json={"age": 30})
    assert res_put.status_code == 404
    assert res_put.json()["detail"] == "Profile not found"

    res_plan = await client.post("/api/profiles/me/calculate-plan")
    assert res_plan.status_code == 404
    assert res_plan.json()["detail"] == "Profile not found"


@pytest.mark.asyncio
async def test_calculate_plan_lose_goal_underweight_current_weight_refused_and_keeps_old_targets(client, fake_db):
    # At 180 cm, smallest healthy whole kg is 60; 59.9 is just below.
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user-a@example.com",
        "gender": "male",
        "age": 25,
        "height_cm": 180.0,
        "weight_kg": 59.9,
        "target_weight_kg": 55.0,  # also below healthy range; current weight check must come first
        "activity_level": "moderately_active",
        "goal": "lose_fat",
        "maintenance_calories": 2400,
        "daily_calorie_target": 2400,
        "daily_protein_target_g": 120,
        "daily_carbs_target_g": 300,
        "daily_fat_target_g": 80,
        "onboarding_completed": True,
    })

    res_refused = await client.post("/api/profiles/me/calculate-plan")
    assert res_refused.status_code == 422
    assert (
        res_refused.json()["detail"]
        == "Your weight is already below the healthy range for your height, so we can't work out a plan to lose more. Choose another goal."
    )
    stored = fake_db.tables["profiles"][0]
    assert stored["maintenance_calories"] == 2400
    assert stored["daily_calorie_target"] == 2400
    assert stored["daily_protein_target_g"] == 120
    assert stored["daily_carbs_target_g"] == 300
    assert stored["daily_fat_target_g"] == 80

    # Maintenance and build muscle (hypertrophy) are unaffected at the same underweight weight
    for other_goal in ("maintenance", "hypertrophy"):
        await client.put("/api/profiles/me", json={"goal": other_goal, "target_weight_kg": None})
        res_other = await client.post("/api/profiles/me/calculate-plan")
        assert res_other.status_code == 200

    # Exactly at the limit (60.0 kg) with lose goal and no target is accepted
    await client.put("/api/profiles/me", json={"weight_kg": 60.0, "goal": "lose_fat", "target_weight_kg": None})
    res_limit = await client.post("/api/profiles/me/calculate-plan")
    assert res_limit.status_code == 200
    assert res_limit.json()["daily_calorie_target"] < res_limit.json()["maintenance_calories"]


@pytest.mark.asyncio
async def test_profile_plan_endpoints_require_auth_401():
    saved_overrides = dict(app.dependency_overrides)
    app.dependency_overrides.clear()
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as ac:
            r_put = await ac.put("/api/profiles/me", json={"age": 30})
            r_plan = await ac.post("/api/profiles/me/calculate-plan")
            assert r_put.status_code == 401
            assert r_plan.status_code == 401
    finally:
        app.dependency_overrides.update(saved_overrides)


@pytest.mark.asyncio
@pytest.mark.parametrize("bad_goal", [0, -1, -5000, 100001])
async def test_put_profile_step_goal_invalid_rejected_422(client, fake_db, bad_goal):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "onboarding_completed": True,
    })
    res = await client.put("/api/profiles/me", json={"step_goal": bad_goal})
    assert res.status_code == 422


@pytest.mark.asyncio
async def test_put_profile_step_goal_and_weight_leave_targets_unchanged(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "weight_kg": 80.0,
        "step_goal": 8000,
        "maintenance_calories": 2500,
        "daily_calorie_target": 2000,
        "daily_protein_target_g": 160,
        "daily_carbs_target_g": 200,
        "daily_fat_target_g": 62,
        "onboarding_completed": True,
    })

    for valid_goal in (1, 100000, None):
        res = await client.put("/api/profiles/me", json={"step_goal": valid_goal})
        assert res.status_code == 200
        body = res.json()
        assert body["step_goal"] == valid_goal
        assert body["maintenance_calories"] == 2500
        assert body["daily_calorie_target"] == 2000
        assert body["daily_protein_target_g"] == 160
        assert body["daily_carbs_target_g"] == 200
        assert body["daily_fat_target_g"] == 62

    res_w = await client.put("/api/profiles/me", json={"weight_kg": 79.2})
    assert res_w.status_code == 200
    body_w = res_w.json()
    assert body_w["weight_kg"] == 79.2
    assert body_w["step_goal"] is None
    assert body_w["maintenance_calories"] == 2500
    assert body_w["daily_calorie_target"] == 2000
    assert body_w["daily_protein_target_g"] == 160
    assert body_w["daily_carbs_target_g"] == 200
    assert body_w["daily_fat_target_g"] == 62
