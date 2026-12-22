from datetime import date, datetime, timedelta, timezone
import uuid
import pytest
from httpx import ASGITransport, AsyncClient

from backend.main import app
from backend.services import dates as dates_service


def _meal(user_id: str, day: str, *, calories: int = 500, protein_g: float = 30.0, carbs_g: float = 50.0, fat_g: float = 15.0, fiber_g: float | None = None, name: str = "Meal") -> dict:
    return {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "name": name,
        "calories": calories,
        "protein_g": protein_g,
        "carbs_g": carbs_g,
        "fat_g": fat_g,
        "fiber_g": fiber_g,
        "meal_type": "lunch",
        "date": day,
        "source": "manual",
    }


@pytest.mark.asyncio
async def test_meals_daily_requires_auth_401():
    saved = dict(app.dependency_overrides)
    app.dependency_overrides.clear()
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as ac:
            res = await ac.get("/api/meals/daily?days=7")
        assert res.status_code == 401
    finally:
        app.dependency_overrides.update(saved)


@pytest.mark.asyncio
@pytest.mark.parametrize("bad_days", [0, -1, 401, "abc"])
async def test_meals_daily_invalid_days_422(client, bad_days):
    res = await client.get(f"/api/meals/daily?days={bad_days}")
    assert res.status_code == 422


@pytest.mark.asyncio
async def test_meals_daily_empty_returns_empty_list(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    res = await client.get("/api/meals/daily?days=30")
    assert res.status_code == 200
    assert res.json() == []


@pytest.mark.asyncio
async def test_meals_daily_shape_fiber_absent_days_user_isolation_and_no_upper_bound(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})

    # Outside window (day 8 ago)
    fake_db.table("meals").insert(_meal("user-a", "2026-12-15", calories=999))
    # Another user's meal inside window
    fake_db.table("meals").insert(_meal("user-b", "2026-12-20", calories=2000))
    # Day with fiber_g = None on all meals -> fiber_g null, fiber_meal_count 0
    fake_db.table("meals").insert(_meal("user-a", "2026-12-16", calories=400, fiber_g=None))
    fake_db.table("meals").insert(_meal("user-a", "2026-12-16", calories=600, fiber_g=None))
    # Day with fiber_g = 0 (counts as filled in!) and fiber_g = None
    fake_db.table("meals").insert(_meal("user-a", "2026-12-18", calories=300, fiber_g=0.0))
    fake_db.table("meals").insert(_meal("user-a", "2026-12-18", calories=350, fiber_g=None))
    # Day with mixed fiber + null
    fake_db.table("meals").insert(_meal("user-a", "2026-12-20", calories=500, protein_g=40.16, carbs_g=50.1, fat_g=10.2, fiber_g=4.5))
    fake_db.table("meals").insert(_meal("user-a", "2026-12-20", calories=600, protein_g=30.2, carbs_g=60.3, fat_g=20.1, fiber_g=None))
    fake_db.table("meals").insert(_meal("user-a", "2026-12-20", calories=700, protein_g=50.0, carbs_g=70.0, fat_g=15.0, fiber_g=5.66))
    # One day ahead of server local today (no upper bound)
    fake_db.table("meals").insert(_meal("user-a", "2026-12-23", calories=250, fiber_g=2.0))

    res = await client.get("/api/meals/daily?days=7")
    assert res.status_code == 200
    rows = res.json()
    # 2026-12-17, 2026-12-19, 2026-12-21, 2026-12-22 are absent (never zero)
    assert [r["date"] for r in rows] == ["2026-12-16", "2026-12-18", "2026-12-20", "2026-12-23"]

    assert rows[0]["calories"] == 1000
    assert rows[0]["fiber_g"] is None
    assert rows[0]["meal_count"] == 2
    assert rows[0]["fiber_meal_count"] == 0

    assert rows[1]["calories"] == 650
    assert rows[1]["fiber_g"] == 0.0
    assert rows[1]["meal_count"] == 2
    assert rows[1]["fiber_meal_count"] == 1

    assert rows[2]["calories"] == 1800
    assert rows[2]["protein_g"] == 120.4
    assert rows[2]["carbs_g"] == 180.4
    assert rows[2]["fat_g"] == 45.3
    assert rows[2]["fiber_g"] == 10.2
    assert rows[2]["meal_count"] == 3
    assert rows[2]["fiber_meal_count"] == 2

    assert rows[3]["date"] == "2026-12-23"
    assert rows[3]["calories"] == 250


@pytest.mark.asyncio
async def test_meals_daily_pages_over_1000_meals(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})

    # 350 days * 3 meals = 1050 meals
    start = date(2026, 12, 22) - timedelta(days=349)
    for d_idx in range(350):
        day_str = (start + timedelta(days=d_idx)).isoformat()
        for m_idx in range(3):
            fake_db.table("meals").insert(
                _meal("user-a", day_str, calories=100 + d_idx + m_idx, fiber_g=2.0)
            )

    res = await client.get("/api/meals/daily?days=400")
    assert res.status_code == 200
    rows = res.json()
    assert len(rows) == 350
    assert rows[0]["date"] == start.isoformat()
    assert rows[0]["calories"] == 100 + 101 + 102
    assert rows[0]["meal_count"] == 3
    assert rows[-1]["date"] == "2026-12-22"
    assert rows[-1]["calories"] == (100 + 349) + (101 + 349) + (102 + 349)
    assert rows[-1]["meal_count"] == 3


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "tz, fixed_utc, expected_included",
    [
        # Kolkata 2026-12-22 23:59 -> today is 12-22, days=1 window starts 12-22 -> 12-21 excluded
        ("Asia/Kolkata", datetime(2026, 12, 22, 18, 29, tzinfo=timezone.utc), ["2026-12-22"]),
        # Kolkata 2026-12-23 00:01 -> today is 12-23, days=1 window starts 12-23 -> 12-22 excluded
        ("Asia/Kolkata", datetime(2026, 12, 22, 18, 31, tzinfo=timezone.utc), []),
        # LA 2026-12-22 23:59 PST -> today is 12-22 -> 12-22 included
        ("America/Los_Angeles", datetime(2026, 12, 23, 7, 59, tzinfo=timezone.utc), ["2026-12-22"]),
        # LA 2026-12-23 00:01 PST -> today is 12-23 -> 12-22 excluded
        ("America/Los_Angeles", datetime(2026, 12, 23, 8, 1, tzinfo=timezone.utc), []),
    ],
)
async def test_meals_daily_respects_local_midnight(client, fake_db, monkeypatch, tz, fixed_utc, expected_included):
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": tz})
    fake_db.table("meals").insert(_meal("user-a", "2026-12-22", calories=400))

    res = await client.get("/api/meals/daily?days=1")
    assert res.status_code == 200
    assert [r["date"] for r in res.json()] == expected_included


@pytest.mark.asyncio
async def test_meals_summary_includes_meal_count_and_fiber_meal_count(client, fake_db):
    fake_db.table("meals").insert(_meal("user-a", "2026-12-14", calories=300, fiber_g=0.0))
    fake_db.table("meals").insert(_meal("user-a", "2026-12-14", calories=400, fiber_g=None))
    fake_db.table("meals").insert(_meal("user-a", "2026-12-14", calories=500, fiber_g=5.5))

    res = await client.get("/api/meals/summary?date=2026-12-14")
    assert res.status_code == 200
    consumed = res.json()["consumed"]
    assert consumed["meal_count"] == 3
    assert consumed["fiber_meal_count"] == 2
    assert consumed["fiber_g"] == 5.5
