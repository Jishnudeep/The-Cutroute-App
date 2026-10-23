import pytest


@pytest.mark.asyncio
async def test_update_profile_with_age_zero_returns_422(client):
    # Age must be between 18 and 100
    response = await client.put("/api/profiles/me", json={"age": 0})
    assert response.status_code == 422


@pytest.mark.asyncio
async def test_calculate_plan_missing_required_field_returns_400(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user-a@example.com",
        "gender": "male",
        "age": 30,
        "height_cm": 180.0,
        "weight_kg": 80.0,
        "activity_level": "moderately_active",
        "goal": None,  # missing required field
        "onboarding_completed": True,
    })

    response = await client.post("/api/profiles/me/calculate-plan")
    assert response.status_code == 400
    assert "Missing required field" in response.json()["detail"]


@pytest.mark.asyncio
async def test_calculate_plan_refused_returns_422(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user-a@example.com",
        "gender": "male",
        "age": 30,
        "height_cm": 180.0,
        "weight_kg": 80.0,
        "target_weight_kg": 40.0,  # BMI < 18.5
        "activity_level": "moderately_active",
        "goal": "lose_fat",
        "onboarding_completed": True,
    })

    response = await client.post("/api/profiles/me/calculate-plan")
    assert response.status_code == 422
