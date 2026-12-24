from datetime import datetime, timedelta, timezone
import uuid
import pytest
from httpx import ASGITransport, AsyncClient

from backend.main import app
from backend.services import dates as dates_service
from backend.tests.fakes import FakeQuery, FakeResponse, FakeSupabase, FakeUniqueViolation


def _valid_meal(**overrides) -> dict:
    base = {
        "name": "Oatmeal",
        "calories": 350,
        "protein_g": 12.5,
        "carbs_g": 55.0,
        "fat_g": 7.5,
        "meal_type": "breakfast",
        "date": "2026-12-14",
    }
    base.update(overrides)
    return base


# --- 401 without overrides and without Authorization header ---

@pytest.mark.asyncio
@pytest.mark.parametrize(
    "method,path,body",
    [
        ("POST", "/api/meals", _valid_meal()),
        ("GET", "/api/meals?date=2026-12-14", None),
        ("GET", "/api/meals/recent", None),
        ("GET", "/api/meals/summary?date=2026-12-14", None),
        ("PUT", f"/api/meals/{uuid.uuid4()}", {"calories": 400}),
        ("DELETE", f"/api/meals/{uuid.uuid4()}", None),
    ],
)
async def test_meals_endpoints_require_auth_401(method, path, body):
    saved = dict(app.dependency_overrides)
    app.dependency_overrides.clear()
    try:
        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as anon_client:
            res = await anon_client.request(method, path, json=body)
        assert res.status_code == 401
        assert res.json()["detail"] == "Not signed in."
    finally:
        app.dependency_overrides.update(saved)


# --- Bounds and closed lists on MealCreate ---

@pytest.mark.asyncio
@pytest.mark.parametrize(
    "field,val",
    [
        ("name", "a"),
        ("name", "a" * 100),
        ("calories", 0),
        ("calories", 5000),
        ("protein_g", 0.0),
        ("protein_g", 1000.0),
        ("carbs_g", 0.0),
        ("carbs_g", 1000.0),
        ("fat_g", 0.0),
        ("fat_g", 1000.0),
        ("fiber_g", 0.0),
        ("fiber_g", 1000.0),
        ("fiber_g", None),
        ("meal_type", "breakfast"),
        ("meal_type", "lunch"),
        ("meal_type", "snack"),
        ("meal_type", "dinner"),
        ("meal_type", "beverage"),
        ("source", "manual"),
        ("source", "photo"),
        ("source", "text"),
        ("source", "repeat"),
    ],
)
async def test_create_meal_valid_bounds_and_lists_accepted(client, field, val):
    res = await client.post("/api/meals", json=_valid_meal(**{field: val}))
    assert res.status_code == 201


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "field,val",
    [
        ("name", ""),
        ("name", "   "),
        ("name", "a" * 101),
        ("calories", -1),
        ("calories", 5001),
        ("calories", 350.5),
        ("protein_g", -0.1),
        ("protein_g", 1000.1),
        ("protein_g", "NaN"),
        ("protein_g", "Infinity"),
        ("protein_g", "-Infinity"),
        ("carbs_g", -0.1),
        ("carbs_g", 1000.1),
        ("carbs_g", "NaN"),
        ("fat_g", -0.1),
        ("fat_g", 1000.1),
        ("fat_g", "Infinity"),
        ("fiber_g", -0.1),
        ("fiber_g", 1000.1),
        ("fiber_g", "NaN"),
        ("meal_type", "brunch"),
        ("meal_type", None),
        ("source", "ai"),
        ("source", None),
        ("date", "not-a-date"),
        ("logged_at", "2026-12-14T10:00:00"),  # naive datetime rejected
        ("id", "not-a-uuid"),
    ],
)
async def test_create_meal_invalid_bounds_and_lists_rejected_422(client, field, val):
    res = await client.post("/api/meals", json=_valid_meal(**{field: val}))
    assert res.status_code == 422


@pytest.mark.asyncio
@pytest.mark.parametrize("required_field", ["name", "calories", "protein_g", "carbs_g", "fat_g", "meal_type", "date"])
async def test_create_meal_missing_required_field_rejected_422(client, required_field):
    payload = _valid_meal()
    payload.pop(required_field)
    res = await client.post("/api/meals", json=payload)
    assert res.status_code == 422


@pytest.mark.asyncio
async def test_create_meal_trims_name_sets_defaults_and_normalizes_logged_at(client):
    res = await client.post(
        "/api/meals",
        json=_valid_meal(
            name="  Greek Yogurt  ",
            logged_at="2026-12-14T17:30:00+05:30",
        ),
    )
    assert res.status_code == 201
    data = res.json()
    assert data["name"] == "Greek Yogurt"
    assert data["source"] == "manual"
    assert datetime.fromisoformat(data["logged_at"].replace("Z", "+00:00")) == datetime(
        2026, 12, 14, 12, 0, 0, tzinfo=timezone.utc
    )

    # Omitted logged_at filled in by server as UTC now
    res2 = await client.post("/api/meals", json=_valid_meal())
    assert res2.status_code == 201
    assert res2.json()["logged_at"] is not None


# --- Idempotent create, 23505 race, 409 cross-user ---

@pytest.mark.asyncio
async def test_create_meal_idempotent_on_id(client, fake_db):
    meal_id = str(uuid.uuid4())
    res1 = await client.post("/api/meals", json=_valid_meal(id=meal_id, name="Eggs", calories=210))
    assert res1.status_code == 201
    stored = res1.json()
    assert stored["id"] == meal_id

    # Second POST with same id and different body returns 200 with original stored row unchanged
    res2 = await client.post("/api/meals", json=_valid_meal(id=meal_id, name="Changed", calories=999))
    assert res2.status_code == 200
    assert res2.json() == stored

    rows = [r for r in fake_db.tables.get("meals", []) if r["id"] == meal_id]
    assert len(rows) == 1
    assert rows[0]["name"] == "Eggs"
    assert rows[0]["calories"] == 210


@pytest.mark.asyncio
async def test_create_meal_idempotent_23505_race_returns_200(client, fake_db, monkeypatch):
    meal_id = str(uuid.uuid4())
    concurrent_row = {
        "id": meal_id,
        "user_id": "user-a",
        "name": "Concurrent Meal",
        "calories": 450,
        "protein_g": 30.0,
        "carbs_g": 40.0,
        "fat_g": 15.0,
        "fiber_g": 4.0,
        "meal_type": "lunch",
        "date": "2026-12-14",
        "source": "manual",
        "logged_at": "2026-12-14T12:00:00+00:00",
        "created_at": "2026-12-14T12:00:00+00:00",
        "updated_at": "2026-12-14T12:00:00+00:00",
    }

    orig_table = fake_db.table

    class RaceTableProxy:
        def __init__(self, inner: FakeQuery):
            self._inner = inner

        def __getattr__(self, name):
            return getattr(self._inner, name)

        def insert(self, row_or_list):
            # Simulate concurrent writer committing right before our insert hits PK violation
            fake_db.tables.setdefault("meals", []).append(dict(concurrent_row))
            raise FakeUniqueViolation("duplicate key value violates unique constraint")

    def racing_table(name: str):
        q = orig_table(name)
        if name == "meals":
            return RaceTableProxy(q)
        return q

    monkeypatch.setattr(fake_db, "table", racing_table)

    res = await client.post("/api/meals", json=_valid_meal(id=meal_id, name="My Attempt", calories=300))
    assert res.status_code == 200
    assert res.json()["name"] == "Concurrent Meal"
    assert res.json()["calories"] == 450


@pytest.mark.asyncio
async def test_create_meal_with_other_users_id_returns_409(client, as_user, fake_db):
    meal_id = str(uuid.uuid4())
    as_user("user-a")
    res_a = await client.post("/api/meals", json=_valid_meal(id=meal_id, name="User A Meal"))
    assert res_a.status_code == 201

    as_user("user-b")
    res_b = await client.post("/api/meals", json=_valid_meal(id=meal_id, name="User B Hijack"))
    assert res_b.status_code == 409

    rows = [r for r in fake_db.tables["meals"] if r["id"] == meal_id]
    assert len(rows) == 1
    assert rows[0]["user_id"] == "user-a"
    assert rows[0]["name"] == "User A Meal"


# --- Partial update (PUT) and delete (DELETE) ---

@pytest.mark.asyncio
async def test_update_meal_partial_and_null_rules(client):
    meal_id = str(uuid.uuid4())
    created = await client.post(
        "/api/meals",
        json=_valid_meal(
            id=meal_id,
            name="Chicken Bowl",
            calories=600,
            protein_g=45.0,
            carbs_g=60.0,
            fat_g=18.0,
            fiber_g=8.0,
            source="photo",
            logged_at="2026-12-14T12:00:00Z",
        ),
    )
    assert created.status_code == 201
    original_logged_at = created.json()["logged_at"]

    # Partial update only changes sent fields
    upd = await client.put(f"/api/meals/{meal_id}", json={"calories": 650, "fiber_g": None})
    assert upd.status_code == 200
    data = upd.json()
    assert data["calories"] == 650
    assert data["fiber_g"] is None
    assert data["name"] == "Chicken Bowl"
    assert data["protein_g"] == 45.0
    assert data["source"] == "photo"
    assert data["logged_at"] == original_logged_at

    # Attempt to change immutable fields alongside an updatable field leaves immutable fields untouched
    upd_imm = await client.put(
        f"/api/meals/{meal_id}",
        json={"name": "Chicken Salad", "source": "manual", "id": str(uuid.uuid4()), "logged_at": "2020-01-01T00:00:00Z"},
    )
    assert upd_imm.status_code == 200
    assert upd_imm.json()["name"] == "Chicken Salad"
    assert upd_imm.json()["id"] == meal_id
    assert upd_imm.json()["source"] == "photo"
    assert upd_imm.json()["logged_at"] == original_logged_at


@pytest.mark.asyncio
@pytest.mark.parametrize("field", ["name", "calories", "protein_g", "carbs_g", "fat_g", "meal_type", "date"])
async def test_update_meal_explicit_null_for_non_fiber_rejected_422(client, field):
    meal_id = str(uuid.uuid4())
    await client.post("/api/meals", json=_valid_meal(id=meal_id))

    res = await client.put(f"/api/meals/{meal_id}", json={field: None})
    assert res.status_code == 422


@pytest.mark.asyncio
async def test_update_meal_empty_body_rejected_422_and_immutable_only_rejected(client):
    meal_id = str(uuid.uuid4())
    await client.post("/api/meals", json=_valid_meal(id=meal_id))

    res_empty = await client.put(f"/api/meals/{meal_id}", json={})
    assert res_empty.status_code == 422
    assert res_empty.json()["detail"]

    res_imm_only = await client.put(f"/api/meals/{meal_id}", json={"source": "repeat"})
    assert res_imm_only.status_code == 422


@pytest.mark.asyncio
async def test_update_and_delete_meal_404_and_invalid_uuid_422(client, as_user, fake_db):
    meal_id = str(uuid.uuid4())
    as_user("user-a")
    await client.post("/api/meals", json=_valid_meal(id=meal_id, name="Mine"))

    # Malformed UUID -> 422
    assert (await client.put("/api/meals/not-a-uuid", json={"calories": 100})).status_code == 422
    assert (await client.delete("/api/meals/not-a-uuid")).status_code == 422

    # Non-existent UUID -> 404
    missing_id = str(uuid.uuid4())
    r_put_missing = await client.put(f"/api/meals/{missing_id}", json={"calories": 100})
    assert r_put_missing.status_code == 404
    assert r_put_missing.json()["detail"] == "Meal not found"

    r_del_missing = await client.delete(f"/api/meals/{missing_id}")
    assert r_del_missing.status_code == 404
    assert r_del_missing.json()["detail"] == "Meal not found"

    # Another user's meal -> 404 and unchanged
    as_user("user-b")
    r_put_other = await client.put(f"/api/meals/{meal_id}", json={"name": "Stolen"})
    assert r_put_other.status_code == 404
    assert r_put_other.json()["detail"] == "Meal not found"

    r_del_other = await client.delete(f"/api/meals/{meal_id}")
    assert r_del_other.status_code == 404
    assert r_del_other.json()["detail"] == "Meal not found"

    row = [r for r in fake_db.tables["meals"] if r["id"] == meal_id][0]
    assert row["name"] == "Mine"

    # Owner deletes successfully
    as_user("user-a")
    r_del = await client.delete(f"/api/meals/{meal_id}")
    assert r_del.status_code == 200
    assert r_del.json() == {"message": "Meal successfully deleted"}
    assert [r for r in fake_db.tables["meals"] if r["id"] == meal_id] == []


# --- List meals & legacy null fields ---

@pytest.mark.asyncio
async def test_get_meals_ordered_by_logged_at_and_reads_legacy_nulls(client, fake_db):
    fake_db.table("meals").insert([
        {
            "id": str(uuid.uuid4()),
            "user_id": "user-a",
            "name": "Dinner Later",
            "calories": 500,
            "protein_g": None,
            "carbs_g": None,
            "fat_g": None,
            "fiber_g": None,
            "meal_type": None,
            "date": "2026-12-14",
            "source": "manual",
            "logged_at": "2026-12-14T20:00:00+00:00",
        },
        {
            "id": str(uuid.uuid4()),
            "user_id": "user-a",
            "name": "Breakfast First",
            "calories": 300,
            "protein_g": 20.0,
            "carbs_g": 30.0,
            "fat_g": 10.0,
            "meal_type": "breakfast",
            "date": "2026-12-14",
            "source": "manual",
            "logged_at": "2026-12-14T08:00:00+00:00",
        },
    ])

    res = await client.get("/api/meals?date=2026-12-14")
    assert res.status_code == 200
    items = res.json()
    assert [m["name"] for m in items] == ["Breakfast First", "Dinner Later"]
    assert items[1]["protein_g"] is None
    assert items[1]["meal_type"] is None

    # Malformed date -> 422
    bad = await client.get("/api/meals?date=2026-13-40")
    assert bad.status_code == 422


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "tz,fixed_utc,expected_date",
    [
        ("Asia/Kolkata", datetime(2026, 3, 1, 20, 0, 0, tzinfo=timezone.utc), "2026-03-02"),
        ("America/Los_Angeles", datetime(2026, 3, 2, 3, 0, 0, tzinfo=timezone.utc), "2026-03-01"),
        ("UTC", datetime(2026, 3, 1, 20, 0, 0, tzinfo=timezone.utc), "2026-03-01"),
    ],
)
async def test_get_meals_and_summary_default_date_uses_user_timezone(client, fake_db, monkeypatch, tz, fixed_utc, expected_date):
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": tz})
    fake_db.table("meals").insert({
        "id": str(uuid.uuid4()),
        "user_id": "user-a",
        "name": "Local Day Meal",
        "calories": 400,
        "protein_g": 25.0,
        "carbs_g": 45.0,
        "fat_g": 12.0,
        "meal_type": "lunch",
        "date": expected_date,
        "source": "manual",
        "logged_at": fixed_utc.isoformat(),
    })

    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)

    meals_res = await client.get("/api/meals")
    assert meals_res.status_code == 200
    assert len(meals_res.json()) == 1
    assert meals_res.json()[0]["date"] == expected_date

    sum_res = await client.get("/api/meals/summary")
    assert sum_res.status_code == 200
    assert sum_res.json()["date"] == expected_date
    assert sum_res.json()["consumed"]["calories"] == 400


# --- Summary ---

@pytest.mark.asyncio
async def test_meal_summary_with_targets_rounding_and_fiber(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "daily_calorie_target": 2000,
        "daily_protein_target_g": 150,
        "daily_carbs_target_g": 200,
        "daily_fat_target_g": 65,
    })
    await client.post(
        "/api/meals",
        json=_valid_meal(name="M1", calories=300, protein_g=20.16, carbs_g=30.1, fat_g=10.2, fiber_g=4.16),
    )
    await client.post(
        "/api/meals",
        json=_valid_meal(name="M2", calories=450, protein_g=30.2, carbs_g=40.2, fat_g=15.3, fiber_g=3.2),
    )

    res = await client.get("/api/meals/summary?date=2026-12-14")
    assert res.status_code == 200
    data = res.json()
    assert data["date"] == "2026-12-14"
    assert data["targets"] == {
        "daily_calorie_target": 2000,
        "daily_protein_target_g": 150,
        "daily_carbs_target_g": 200,
        "daily_fat_target_g": 65,
    }
    assert data["consumed"] == {
        "calories": 750,
        "protein_g": 50.4,
        "carbs_g": 70.3,
        "fat_g": 25.5,
        "fiber_g": 7.4,
        "meal_count": 2,
        "fiber_meal_count": 2,
    }
    assert isinstance(data["consumed"]["calories"], int)


@pytest.mark.asyncio
async def test_meal_summary_null_targets_no_profile_null_macros_and_empty_day(client, fake_db):
    # 1. No profile row at all -> 200 with targets=None and real totals (zeros when empty)
    res_empty_no_profile = await client.get("/api/meals/summary?date=2026-12-14")
    assert res_empty_no_profile.status_code == 200
    assert res_empty_no_profile.json() == {
        "date": "2026-12-14",
        "targets": None,
        "consumed": {
            "calories": 0,
            "protein_g": 0.0,
            "carbs_g": 0.0,
            "fat_g": 0.0,
            "fiber_g": 0.0,
            "meal_count": 0,
            "fiber_meal_count": 0,
        },
        "cardio_adds_to_budget": False,
        "cardio_kcal": 0,
    }

    # Add an old row with null macros and a new row without profile
    fake_db.table("meals").insert({
        "id": str(uuid.uuid4()),
        "user_id": "user-a",
        "name": "Legacy",
        "calories": 250,
        "protein_g": None,
        "carbs_g": None,
        "fat_g": None,
        "fiber_g": None,
        "meal_type": None,
        "date": "2026-12-14",
    })
    await client.post("/api/meals", json=_valid_meal(calories=150, protein_g=10.0, carbs_g=15.0, fat_g=5.0, fiber_g=2.0))

    res_no_profile_with_meals = await client.get("/api/meals/summary?date=2026-12-14")
    assert res_no_profile_with_meals.status_code == 200
    assert res_no_profile_with_meals.json()["targets"] is None
    assert res_no_profile_with_meals.json()["consumed"] == {
        "calories": 400,
        "protein_g": 10.0,
        "carbs_g": 15.0,
        "fat_g": 5.0,
        "fiber_g": 2.0,
        "meal_count": 2,
        "fiber_meal_count": 1,
    }

    # 2. Profile exists with all-null targets (tracking only) -> targets=None
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "daily_calorie_target": None,
        "daily_protein_target_g": None,
        "daily_carbs_target_g": None,
        "daily_fat_target_g": None,
    })
    res_null_targets = await client.get("/api/meals/summary?date=2026-12-14")
    assert res_null_targets.status_code == 200
    assert res_null_targets.json()["targets"] is None
    assert res_null_targets.json()["consumed"]["calories"] == 400

    # Malformed date -> 422
    assert (await client.get("/api/meals/summary?date=bad")).status_code == 422


# --- Recent meals ---

@pytest.mark.asyncio
async def test_recent_meals_order_dedup_limit_and_user_isolation(client, as_user, fake_db):
    # Another user's meal must never appear
    as_user("user-b")
    await client.post("/api/meals", json=_valid_meal(name="User B Secret", logged_at="2026-12-14T23:00:00Z"))

    as_user("user-a")
    await client.post("/api/meals", json=_valid_meal(name="Flat White", calories=120, logged_at="2026-12-12T08:00:00Z"))
    await client.post("/api/meals", json=_valid_meal(name="Chicken Rice", calories=550, logged_at="2026-12-13T12:00:00Z"))
    await client.post("/api/meals", json=_valid_meal(name="  flat   white ", calories=140, logged_at="2026-12-14T08:30:00Z"))
    await client.post("/api/meals", json=_valid_meal(name="Protein Shake", calories=180, logged_at="2026-12-14T16:00:00Z"))

    res = await client.get("/api/meals/recent")
    assert res.status_code == 200
    items = res.json()
    assert [m["name"] for m in items] == ["Protein Shake", "flat   white", "Chicken Rice"]
    # Newest "Flat White" row returned (calories 140, not 120)
    assert items[1]["calories"] == 140

    # Limit parameter
    res_lim = await client.get("/api/meals/recent?limit=2")
    assert res_lim.status_code == 200
    assert len(res_lim.json()) == 2
    assert [m["name"] for m in res_lim.json()] == ["Protein Shake", "flat   white"]

    # Limit bounds: 0 and 21 -> 422
    assert (await client.get("/api/meals/recent?limit=0")).status_code == 422
    assert (await client.get("/api/meals/recent?limit=21")).status_code == 422


@pytest.mark.asyncio
async def test_recent_meals_looks_at_at_most_200_rows(client, fake_db):
    base_dt = datetime(2026, 1, 1, 0, 0, tzinfo=timezone.utc)
    # Insert 5 older rows with unique names, then 200 newer rows with 2 alternating names
    rows = []
    for i in range(5):
        rows.append({
            "id": str(uuid.uuid4()),
            "user_id": "user-a",
            "name": f"Old Unique {i}",
            "calories": 100,
            "protein_g": 5.0,
            "carbs_g": 10.0,
            "fat_g": 2.0,
            "meal_type": "snack",
            "date": "2026-01-01",
            "source": "manual",
            "logged_at": (base_dt + timedelta(minutes=i)).isoformat(),
        })
    for i in range(200):
        rows.append({
            "id": str(uuid.uuid4()),
            "user_id": "user-a",
            "name": "Recent A" if i % 2 == 0 else "Recent B",
            "calories": 200,
            "protein_g": 10.0,
            "carbs_g": 20.0,
            "fat_g": 5.0,
            "meal_type": "lunch",
            "date": "2026-01-02",
            "source": "manual",
            "logged_at": (base_dt + timedelta(hours=1, minutes=i)).isoformat(),
        })
    fake_db.table("meals").insert(rows)

    res = await client.get("/api/meals/recent?limit=8")
    assert res.status_code == 200
    names = [m["name"] for m in res.json()]
    assert names == ["Recent B", "Recent A"]
