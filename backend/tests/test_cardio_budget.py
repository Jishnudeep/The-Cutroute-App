import uuid
import pytest
from postgrest.exceptions import APIError


def _cardio(user_id: str, day: str, calories_burned: int | None) -> dict:
    return {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "type": "running",
        "activity_type": "running",
        "intensity": "moderate",
        "duration_minutes": 30,
        "calories_burned": calories_burned,
        "distance_km": 4.0,
        "date": day,
    }


@pytest.mark.asyncio
async def test_summary_with_no_cardio_returns_false_and_zero(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "onboarding_completed": True,
    })

    res = await client.get("/api/meals/summary?date=2026-12-23")
    assert res.status_code == 200
    body = res.json()
    assert body["cardio_adds_to_budget"] is False
    assert body["cardio_kcal"] == 0


@pytest.mark.asyncio
async def test_summary_cardio_kcal_filters_date_user_ignores_null_and_sums(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "daily_calorie_target": 2000,
        "cardio_adds_to_budget": False,
        "onboarding_completed": True,
    })
    fake_db.table("cardio_sessions").insert([
        _cardio("user-a", "2026-12-23", 140),
        _cardio("user-a", "2026-12-23", 210),
        _cardio("user-a", "2026-12-23", None),  # no calories -> adds nothing
        _cardio("user-a", "2026-12-22", 500),  # different date -> excluded
        _cardio("user-b", "2026-12-23", 700),  # different user -> excluded
    ])

    res = await client.get("/api/meals/summary?date=2026-12-23")
    assert res.status_code == 200
    body = res.json()
    assert body["cardio_adds_to_budget"] is False
    assert body["cardio_kcal"] == 350
    assert body["targets"]["daily_calorie_target"] == 2000


@pytest.mark.asyncio
async def test_put_cardio_adds_to_budget_saved_and_returned_by_profile_and_summary(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "onboarding_completed": True,
    })
    fake_db.table("cardio_sessions").insert(_cardio("user-a", "2026-12-23", 180))

    put_on = await client.put("/api/profiles/me", json={"cardio_adds_to_budget": True})
    assert put_on.status_code == 200
    assert put_on.json()["cardio_adds_to_budget"] is True

    get_prof = await client.get("/api/profiles/me")
    assert get_prof.status_code == 200
    assert get_prof.json()["cardio_adds_to_budget"] is True

    get_sum = await client.get("/api/meals/summary?date=2026-12-23")
    assert get_sum.status_code == 200
    assert get_sum.json()["cardio_adds_to_budget"] is True
    assert get_sum.json()["cardio_kcal"] == 180

    put_off = await client.put("/api/profiles/me", json={"cardio_adds_to_budget": False})
    assert put_off.status_code == 200
    assert put_off.json()["cardio_adds_to_budget"] is False

    get_sum_off = await client.get("/api/meals/summary?date=2026-12-23")
    assert get_sum_off.status_code == 200
    assert get_sum_off.json()["cardio_adds_to_budget"] is False
    assert get_sum_off.json()["cardio_kcal"] == 180


@pytest.mark.asyncio
async def test_put_cardio_adds_to_budget_null_returns_422(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "onboarding_completed": True,
    })

    res = await client.put("/api/profiles/me", json={"cardio_adds_to_budget": None})
    assert res.status_code == 422
    assert any(
        err["loc"] == ["body", "cardio_adds_to_budget"]
        for err in res.json()["detail"]
    )

    res_with_other = await client.put(
        "/api/profiles/me",
        json={"cardio_adds_to_budget": None, "step_goal": 9000},
    )
    assert res_with_other.status_code == 422
    assert any(
        err["loc"] == ["body", "cardio_adds_to_budget"]
        for err in res_with_other.json()["detail"]
    )


@pytest.mark.asyncio
async def test_stored_null_cardio_adds_to_budget_returns_false(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "cardio_adds_to_budget": None,
        "onboarding_completed": True,
    })

    prof_res = await client.get("/api/profiles/me")
    assert prof_res.status_code == 200
    assert prof_res.json()["cardio_adds_to_budget"] is False

    sum_res = await client.get("/api/meals/summary?date=2026-12-23")
    assert sum_res.status_code == 200
    assert sum_res.json()["cardio_adds_to_budget"] is False


@pytest.mark.asyncio
async def test_missing_column_profile_and_summary_keep_working(client, fake_db):
    fake_db.drop_column("profiles", "cardio_adds_to_budget")
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "daily_calorie_target": 2100,
        "onboarding_completed": True,
    })
    fake_db.table("cardio_sessions").insert([
        _cardio("user-a", "2026-12-23", 120),
        _cardio("user-a", "2026-12-23", 80),
    ])

    prof_res = await client.get("/api/profiles/me")
    assert prof_res.status_code == 200
    assert prof_res.json()["cardio_adds_to_budget"] is False

    sum_res = await client.get("/api/meals/summary?date=2026-12-23")
    assert sum_res.status_code == 200
    sum_body = sum_res.json()
    assert sum_body["cardio_adds_to_budget"] is False
    assert sum_body["cardio_kcal"] == 200
    assert sum_body["targets"]["daily_calorie_target"] == 2100

    put_setting = await client.put("/api/profiles/me", json={"cardio_adds_to_budget": True})
    assert put_setting.status_code == 503
    assert (
        put_setting.json()["detail"]
        == "Counting cardio calories isn't available yet. The database needs an update."
    )

    put_steps = await client.put("/api/profiles/me", json={"step_goal": 12000})
    assert put_steps.status_code == 200
    assert put_steps.json()["step_goal"] == 12000


@pytest.mark.asyncio
async def test_missing_column_new_user_first_profile_get_works(client, fake_db):
    fake_db.drop_column("profiles", "cardio_adds_to_budget")
    assert fake_db.tables.get("profiles", []) == []

    res = await client.get("/api/profiles/me", headers={"X-Timezone": "Asia/Kolkata"})
    assert res.status_code == 200
    body = res.json()
    assert body["id"] == "user-a"
    assert body["timezone"] == "Asia/Kolkata"
    assert body["cardio_adds_to_budget"] is False


@pytest.mark.asyncio
async def test_missing_column_42703_on_update_returns_503(client, fake_db, monkeypatch):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "onboarding_completed": True,
    })

    from backend.tests.fakes import FakeQuery

    async def fail_execute(self):
        if self.table_name == "profiles":
            raise APIError({
                "message": "column profiles.cardio_adds_to_budget does not exist",
                "code": "42703",
                "hint": None,
                "details": None,
            })
        return await orig_execute(self)

    orig_execute = FakeQuery.execute
    monkeypatch.setattr(FakeQuery, "execute", fail_execute)

    res = await client.put("/api/profiles/me", json={"cardio_adds_to_budget": True})
    assert res.status_code == 503
    assert (
        res.json()["detail"]
        == "Counting cardio calories isn't available yet. The database needs an update."
    )


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "code, message",
    [
        ("XX000", "internal database failure"),
        ("PGRST204", "Could not find the 'other_col' column of 'profiles' in the schema cache"),
        ("42703", "column profiles.other_col does not exist"),
    ],
)
async def test_other_db_error_on_profile_update_not_turned_into_503(
    client, fake_db, monkeypatch, code, message
):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "onboarding_completed": True,
    })

    from backend.tests.fakes import FakeQuery

    orig_execute = FakeQuery.execute

    async def fail_execute(self):
        if self.table_name == "profiles":
            raise APIError({
                "message": message,
                "code": code,
                "hint": None,
                "details": None,
            })
        return await orig_execute(self)

    monkeypatch.setattr(FakeQuery, "execute", fail_execute)

    res = await client.put("/api/profiles/me", json={"cardio_adds_to_budget": True})
    assert res.status_code == 500
    assert res.json()["detail"] == "Something went wrong. Please try again."


@pytest.mark.asyncio
async def test_fake_supabase_missing_column_contract(fake_db):
    fake_db.drop_column("profiles", "cardio_adds_to_budget")
    fake_db.tables["profiles"] = [
        {"id": "user-a", "email": "a@example.com", "cardio_adds_to_budget": True}
    ]

    # Writing raises PGRST204
    with pytest.raises(APIError) as upd_exc:
        await fake_db.table("profiles").update({"cardio_adds_to_budget": False}).eq("id", "user-a").execute()
    assert upd_exc.value.code == "PGRST204"
    assert "cardio_adds_to_budget" in upd_exc.value.message

    # Naming it in select raises 42703
    with pytest.raises(APIError) as sel_exc:
        await fake_db.table("profiles").select("id, cardio_adds_to_budget").eq("id", "user-a").execute()
    assert sel_exc.value.code == "42703"
    assert "cardio_adds_to_budget" in sel_exc.value.message

    # select("*") omits it
    star_res = await fake_db.table("profiles").select("*").eq("id", "user-a").execute()
    assert "cardio_adds_to_budget" not in star_res.data[0]
