import pytest
from backend.tests.fakes import FakeUniqueViolation


@pytest.mark.asyncio
async def test_fake_insert_select_filters_by_user(client, fake_db):
    fake_db.table("meals").insert([
        {
            "name": "Oatmeal",
            "calories": 350,
            "date": "2026-01-01",
            "user_id": "user-a",
        },
        {
            "name": "Chicken Rice",
            "calories": 600,
            "date": "2026-01-01",
            "user_id": "user-a",
        },
        {
            "name": "Salad",
            "calories": 200,
            "date": "2026-01-01",
            "user_id": "user-b",
        },
    ])

    response = await client.get("/api/meals?date=2026-01-01")
    assert response.status_code == 200
    data = response.json()
    assert len(data) == 2
    assert all(item["user_id"] == "user-a" for item in data)
    assert {item["name"] for item in data} == {"Oatmeal", "Chicken Rice"}


@pytest.mark.asyncio
async def test_fake_upsert_on_conflict_replaces_row(fake_db):
    fake_db.table("weights").insert({
        "id": "w1",
        "user_id": "user-a",
        "date": "2026-01-01",
        "weight_kg": 80.0,
    })

    # Upsert with matching on_conflict="user_id,date" should update
    res = await fake_db.table("weights").upsert(
        {"user_id": "user-a", "date": "2026-01-01", "weight_kg": 81.5},
        on_conflict="user_id,date",
    ).execute()
    assert len(res.data) == 1
    assert res.data[0]["weight_kg"] == 81.5

    # Table should still have exactly 1 row
    check = await fake_db.table("weights").select("*").execute()
    assert len(check.data) == 1
    assert check.data[0]["weight_kg"] == 81.5

    # Upsert with different conflict key should insert a new row
    res2 = await fake_db.table("weights").upsert(
        {"user_id": "user-a", "date": "2026-01-02", "weight_kg": 81.0},
        on_conflict="user_id,date",
    ).execute()
    assert len(res2.data) == 1
    check2 = await fake_db.table("weights").select("*").execute()
    assert len(check2.data) == 2


@pytest.mark.asyncio
async def test_fake_unique_violation_raises(fake_db):
    fake_db.add_unique_constraint("weights", ("user_id", "date"))
    fake_db.table("weights").insert({
        "id": "w1",
        "user_id": "user-a",
        "date": "2026-01-01",
        "weight_kg": 80.0,
    })

    # Duplicate id raises FakeUniqueViolation
    with pytest.raises(FakeUniqueViolation):
        fake_db.table("weights").insert({
            "id": "w1",
            "user_id": "user-b",
            "date": "2026-01-02",
            "weight_kg": 85.0,
        })

    # Duplicate (user_id, date) constraint raises FakeUniqueViolation
    with pytest.raises(FakeUniqueViolation):
        fake_db.table("weights").insert({
            "id": "w2",
            "user_id": "user-a",
            "date": "2026-01-01",
            "weight_kg": 82.0,
        })


def test_fake_unique_violation_is_postgrest_api_error():
    from postgrest.exceptions import APIError

    err = FakeUniqueViolation("duplicate")
    assert isinstance(err, APIError)
    assert err.code == "23505"


@pytest.mark.asyncio
async def test_fake_multiple_orders_honored_in_order(fake_db):
    fake_db.table("items").insert([
        {"id": "1", "day": "2026-01-01", "created_at": "2026-01-01T10:00:00+00:00"},
        {"id": "2", "day": "2026-01-02", "created_at": "2026-01-01T08:00:00+00:00"},
        {"id": "3", "day": "2026-01-02", "created_at": "2026-01-01T12:00:00+00:00"},
        {"id": "4", "day": "2026-01-01", "created_at": "2026-01-05T14:00:00+00:00"},
    ])
    res = await (
        fake_db.table("items")
        .select("*")
        .order("day", desc=True)
        .order("created_at", desc=True)
        .execute()
    )
    assert [r["id"] for r in res.data] == ["3", "2", "4", "1"]
