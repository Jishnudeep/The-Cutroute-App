from datetime import datetime, timezone
import pytest
from backend.services import dates as dates_service


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "tz, fixed_utc, local_today_str, first_day_str, day_before_str, next_day_str",
    [
        (
            "Asia/Kolkata",
            datetime(2026, 3, 1, 20, 0, 0, tzinfo=timezone.utc),
            "2026-03-02",
            "2026-02-24",
            "2026-02-23",
            "2026-03-03",
        ),
        (
            "America/Los_Angeles",
            datetime(2026, 3, 2, 3, 0, 0, tzinfo=timezone.utc),
            "2026-03-01",
            "2026-02-23",
            "2026-02-22",
            "2026-03-02",
        ),
        (
            "UTC",
            datetime(2026, 3, 2, 3, 0, 0, tzinfo=timezone.utc),
            "2026-03-02",
            "2026-02-24",
            "2026-02-23",
            "2026-03-03",
        ),
    ],
)
async def test_weight_history_window_respects_timezone(
    client, fake_db, monkeypatch, tz, fixed_utc, local_today_str, first_day_str, day_before_str, next_day_str
):
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": tz})
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)

    for idx, day in enumerate([day_before_str, first_day_str, local_today_str, next_day_str]):
        res = await client.post("/api/weight", json={"weight_kg": 75.0 + idx, "date": day})
        assert res.status_code == 200

    res = await client.get("/api/weight?days=7")
    assert res.status_code == 200
    assert [row["date"] for row in res.json()] == [next_day_str, local_today_str, first_day_str]


@pytest.mark.asyncio
async def test_weight_history_days_bounds_1_to_365(client, fake_db, monkeypatch):
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 3, 2, 12, 0, 0, tzinfo=timezone.utc))

    await client.post("/api/weight", json={"weight_kg": 75.0, "date": "2026-03-01"})
    await client.post("/api/weight", json={"weight_kg": 75.5, "date": "2026-03-02"})

    assert (await client.get("/api/weight?days=0")).status_code == 422
    assert (await client.get("/api/weight?days=366")).status_code == 422

    r1 = await client.get("/api/weight?days=1")
    assert r1.status_code == 200
    assert [row["date"] for row in r1.json()] == ["2026-03-02"]

    r365 = await client.get("/api/weight?days=365")
    assert r365.status_code == 200
    assert len(r365.json()) == 2


@pytest.mark.asyncio
async def test_weight_latest_uses_stored_local_dates_regardless_of_utc_clock(client, fake_db, monkeypatch):
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "Asia/Kolkata"})
    # UTC is 2026-03-01, Kolkata is 2026-03-02, phone already logged 2026-03-03
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 3, 1, 20, 0, 0, tzinfo=timezone.utc))

    await client.post("/api/weight", json={"weight_kg": 74.0, "date": "2026-03-01"})
    await client.post("/api/weight", json={"weight_kg": 73.5, "date": "2026-03-03"})

    latest = await client.get("/api/weight/latest")
    assert latest.status_code == 200
    assert latest.json()["date"] == "2026-03-03"
    assert latest.json()["weight_kg"] == 73.5
