from datetime import date, datetime, timezone
import pytest
from backend.services.dates import (
    local_date,
    month_bounds,
    today_in,
    validate_timezone,
)


def test_local_date_respects_timezone():
    # UTC 2026-02-01 00:30:00+00:00 in America/Los_Angeles (UTC-8) is 2026-01-31
    dt_la = datetime(2026, 2, 1, 0, 30, 0, tzinfo=timezone.utc)
    assert local_date(dt_la, "America/Los_Angeles") == date(2026, 1, 31)

    # 2026-02-01 07:30 UTC in America/Los_Angeles (UTC-8) is 2026-01-31 (23:30)
    dt_la2 = datetime(2026, 2, 1, 7, 30, 0, tzinfo=timezone.utc)
    assert local_date(dt_la2, "America/Los_Angeles") == date(2026, 1, 31)

    # UTC 2026-01-31 18:30:00+00:00 in Asia/Kolkata (UTC+5:30) is 2026-02-01
    dt_kolkata = datetime(2026, 1, 31, 18, 30, 0, tzinfo=timezone.utc)
    assert local_date(dt_kolkata, "Asia/Kolkata") == date(2026, 2, 1)


def test_local_date_dst_transition():
    # America/New_York DST change on 2026-03-08
    dt1 = datetime(2026, 3, 8, 10, 30, 0, tzinfo=timezone.utc)
    assert local_date(dt1, "America/New_York") == date(2026, 3, 8)

    dt2 = datetime(2026, 3, 8, 4, 59, 0, tzinfo=timezone.utc)
    assert local_date(dt2, "America/New_York") == date(2026, 3, 7)


def test_local_date_rejects_naive_datetime():
    naive = datetime(2026, 1, 1, 12, 0, 0)
    with pytest.raises(ValueError, match="naive"):
        local_date(naive, "Asia/Kolkata")


def test_local_date_rejects_unknown_timezone():
    dt = datetime(2026, 1, 1, 12, 0, 0, tzinfo=timezone.utc)
    with pytest.raises(ValueError, match="unknown|invalid"):
        local_date(dt, "Mars/Olympus")


def test_today_in():
    dt = datetime(2026, 2, 1, 0, 30, 0, tzinfo=timezone.utc)
    assert today_in("America/Los_Angeles", now=dt) == date(2026, 1, 31)
    assert today_in("Asia/Kolkata", now=dt) == date(2026, 2, 1)


def test_month_bounds():
    assert month_bounds("2026-02") == (date(2026, 2, 1), date(2026, 2, 28))
    assert month_bounds("2024-02") == (date(2024, 2, 1), date(2024, 2, 29))

    with pytest.raises(ValueError):
        month_bounds("2026-13")

    with pytest.raises(ValueError):
        month_bounds("not-a-month")


def test_validate_timezone():
    assert validate_timezone("Asia/Kolkata") == "Asia/Kolkata"
    assert validate_timezone("America/Los_Angeles") == "America/Los_Angeles"
    assert validate_timezone("UTC") == "UTC"

    with pytest.raises(ValueError):
        validate_timezone("Mars/Olympus")


@pytest.mark.asyncio
async def test_window_start_date_uses_user_timezone_and_days(monkeypatch):
    from backend.services import dates as dates_service
    from backend.services.dates import window_start_date
    from backend.tests.fakes import FakeSupabase

    fake_db = FakeSupabase()
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "Asia/Kolkata"})
    monkeypatch.setattr(
        dates_service,
        "utc_now",
        lambda: datetime(2026, 3, 1, 20, 0, 0, tzinfo=timezone.utc),  # 2026-03-02 in Kolkata
    )

    assert await window_start_date(fake_db, "user-a", 1) == "2026-03-02"
    assert await window_start_date(fake_db, "user-a", 7) == "2026-02-24"
