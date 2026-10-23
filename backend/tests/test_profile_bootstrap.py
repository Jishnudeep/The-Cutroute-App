import pytest


@pytest.mark.asyncio
async def test_get_profile_me_bootstraps_profile_with_header_timezone(client, fake_db):
    # User has no profile in fake_db
    assert len(fake_db.tables.get("profiles", [])) == 0

    response = await client.get("/api/profiles/me", headers={"X-Timezone": "Asia/Kolkata"})
    assert response.status_code == 200
    data = response.json()
    assert data["id"] == "user-a"
    assert data["timezone"] == "Asia/Kolkata"

    # Profile exists in fake_db
    profiles = fake_db.tables.get("profiles", [])
    assert len(profiles) == 1
    assert profiles[0]["timezone"] == "Asia/Kolkata"


@pytest.mark.asyncio
async def test_get_profile_me_returns_existing_without_overwriting(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "user-a@example.com",
        "name": "Original Name",
        "timezone": "America/New_York",
        "onboarding_completed": True,
    })

    # Call with a different X-Timezone header
    response = await client.get("/api/profiles/me", headers={"X-Timezone": "Asia/Kolkata"})
    assert response.status_code == 200
    data = response.json()
    assert data["name"] == "Original Name"
    assert data["timezone"] == "America/New_York"  # Existing profile not overwritten


@pytest.mark.asyncio
async def test_get_profile_me_invalid_timezone_falls_back_to_utc(client, fake_db):
    response = await client.get("/api/profiles/me", headers={"X-Timezone": "Invalid/Timezone"})
    assert response.status_code == 200
    data = response.json()
    assert data["timezone"] == "UTC"


@pytest.mark.asyncio
async def test_put_profile_me_validates_timezone(client, fake_db):
    # Ensure profile exists
    await client.get("/api/profiles/me")

    # Valid timezone update succeeds
    res_valid = await client.put("/api/profiles/me", json={"timezone": "Europe/London"})
    assert res_valid.status_code == 200
    assert res_valid.json()["timezone"] == "Europe/London"

    # Invalid timezone update fails with 422
    res_invalid = await client.put("/api/profiles/me", json={"timezone": "Mars/Olympus"})
    assert res_invalid.status_code == 422
