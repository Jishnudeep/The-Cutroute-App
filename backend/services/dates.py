import calendar
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError
from supabase import AsyncClient

try:
    from dateutil import tz as dateutil_tz
except ImportError:
    dateutil_tz = None


def utc_now() -> datetime:
    """Returns the current timezone-aware UTC datetime (single clock seam for tests)."""
    return datetime.now(timezone.utc)


def _get_tz(tz_name: str):
    try:
        return ZoneInfo(tz_name)
    except (ZoneInfoNotFoundError, KeyError, ValueError) as e:
        if dateutil_tz is not None:
            tz_obj = dateutil_tz.gettz(tz_name)
            if tz_obj is not None:
                return tz_obj
        raise ValueError(f"Invalid or unknown timezone: {tz_name}") from e


def validate_timezone(tz_name: str) -> str:
    """Validates an IANA timezone string; returns the name or raises ValueError."""
    _get_tz(tz_name)
    return tz_name


def local_date(moment: datetime, tz_name: str) -> date:
    """Converts a timezone-aware datetime to the calendar date in tz_name."""
    if moment.tzinfo is None or moment.tzinfo.utcoffset(moment) is None:
        raise ValueError("Cannot convert naive datetime to local date; moment must be timezone-aware.")

    zone = _get_tz(tz_name)
    return moment.astimezone(zone).date()


def today_in(tz_name: str, now: datetime | None = None) -> date:
    """Returns today's date in tz_name for the given moment (or current UTC now)."""
    if now is None:
        now = utc_now()
    return local_date(now, tz_name)


def local_day_end_utc(day: date, tz_name: str) -> datetime:
    """Returns the UTC timestamp for the end (23:59:59.999999) of `day` in `tz_name`."""
    zone = _get_tz(tz_name)
    return datetime(day.year, day.month, day.day, 23, 59, 59, 999999, tzinfo=zone).astimezone(timezone.utc)


async def get_user_timezone(supabase_client: AsyncClient, user_id: str) -> str:
    """Fetches the user's profile timezone, defaulting to 'UTC' when missing or invalid."""
    res = await supabase_client.table("profiles").select("timezone").eq("id", user_id).execute()
    if res.data and res.data[0].get("timezone"):
        try:
            return validate_timezone(res.data[0]["timezone"])
        except ValueError:
            return "UTC"
    return "UTC"


async def window_start_date(supabase_client: AsyncClient, user_id: str, days: int) -> str:
    """Returns the ISO date for the first day of an N-day window ending on user's local today."""
    tz = await get_user_timezone(supabase_client, user_id)
    return (today_in(tz) - timedelta(days=days - 1)).isoformat()


def month_bounds(month: str) -> tuple[date, date]:
    """Returns (start_date, end_date) for a 'YYYY-MM' string, or raises ValueError."""
    parts = month.split("-")
    if len(parts) != 2:
        raise ValueError(f"Invalid month format: {month}. Expected YYYY-MM.")

    try:
        year = int(parts[0])
        m = int(parts[1])
        if not (1 <= m <= 12):
            raise ValueError(f"Month must be between 1 and 12, got: {m}")
        _, last_day = calendar.monthrange(year, m)
        return date(year, m, 1), date(year, m, last_day)
    except Exception as e:
        raise ValueError(f"Invalid month string: {month}") from e
