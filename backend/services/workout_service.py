import logging
from collections.abc import Callable
from datetime import datetime, timezone
from typing import Any
from supabase import AsyncClient

from backend.services.workout_stats import estimate_1rm

logger = logging.getLogger("cutroute.workouts")

# PostgREST returns at most 1000 rows per select query by default.
MAX_QUERY_ROWS = 1000


def parse_datetime(dt_str: str) -> datetime:
    """Parse datetime string to a timezone-aware UTC datetime."""
    clean_str = dt_str.replace("Z", "+00:00")
    try:
        dt = datetime.fromisoformat(clean_str)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        else:
            dt = dt.astimezone(timezone.utc)
        return dt
    except Exception as e:
        logger.error("Failed to parse datetime '%s': %s", dt_str, str(e))
        raise ValueError(f"Invalid datetime format: {dt_str}") from e


def sort_sets_logged(sets: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Sort logged sets by logged_at ascending (rows without logged_at last), then set_number."""
    def _key(s: dict[str, Any]) -> tuple[bool, float, int]:
        la = s.get("logged_at")
        set_num = int(s.get("set_number") or 0)
        if la is None:
            return (True, 0.0, set_num)
        return (False, parse_datetime(str(la)).timestamp(), set_num)

    return sorted(sets, key=_key)


def compute_duration_minutes(start_time: Any, end_time: Any) -> int | None:
    """Return rounded non-negative duration in minutes when end_time is present."""
    if not end_time:
        return None
    st = parse_datetime(str(start_time))
    et = parse_datetime(str(end_time))
    return max(0, round((et - st).total_seconds() / 60))


async def fetch_routine_names(
    supabase_client: AsyncClient,
    user_id: str,
    routine_ids: list[str | None],
) -> dict[str, str]:
    """Fetch owned routine names for the given ids in a single query."""
    unique_ids = sorted({str(rid) for rid in routine_ids if rid})
    if not unique_ids:
        return {}

    res = await (
        supabase_client.table("routines")
        .select("id, name")
        .eq("user_id", user_id)
        .in_("id", unique_ids)
        .execute()
    )
    return {
        str(row["id"]): row["name"]
        for row in (res.data or [])
        if row.get("id") and row.get("name") is not None
    }


async def fetch_all_rows(build_query: Callable[[], Any]) -> list[dict[str, Any]]:
    """Page through a PostgREST select query in MAX_QUERY_ROWS blocks using .range()."""
    rows: list[dict[str, Any]] = []
    offset = 0
    while True:
        res = await build_query().range(offset, offset + MAX_QUERY_ROWS - 1).execute()
        batch = res.data or []
        rows.extend(batch)
        if len(batch) < MAX_QUERY_ROWS:
            break
        offset += MAX_QUERY_ROWS
    return rows


async def compute_record_exercise_ids(
    supabase_client: AsyncClient,
    user_id: str,
    session: dict[str, Any],
    sets: list[dict[str, Any]],
) -> list[str]:
    """Return sorted exercise_ids whose best est_1rm in this completed session strictly beats
    every earlier completed session (by start_time) with at least one earlier completed session.
    """
    if session.get("status") != "completed" or not sets:
        return []

    current_best: dict[str, float] = {}
    for s in sets:
        ex_id = s.get("exercise_id")
        if not ex_id:
            continue
        ex_key = str(ex_id)
        est = estimate_1rm(float(s.get("weight_kg") or 0.0), int(s.get("reps") or 0))
        if ex_key not in current_best or est > current_best[ex_key]:
            current_best[ex_key] = est

    if not current_best:
        return []

    current_start = parse_datetime(str(session["start_time"]))
    current_id = str(session["id"])

    all_completed = await fetch_all_rows(
        lambda: (
            supabase_client.table("workout_sessions")
            .select("id, start_time")
            .eq("user_id", user_id)
            .eq("status", "completed")
            .order("start_time")
            .order("id")
        )
    )
    earlier_session_ids = {
        str(row["id"])
        for row in all_completed
        if str(row.get("id")) != current_id
        and row.get("start_time") is not None
        and parse_datetime(str(row["start_time"])) < current_start
    }
    if not earlier_session_ids:
        return []

    exercise_ids = list(current_best.keys())
    all_sets = await fetch_all_rows(
        lambda: (
            supabase_client.table("workout_sets_logged")
            .select("session_id, exercise_id, reps, weight_kg")
            .eq("user_id", user_id)
            .in_("exercise_id", exercise_ids)
            .order("logged_at")
            .order("id")
        )
    )

    earlier_best: dict[str, float] = {}
    for row in all_sets:
        sid = row.get("session_id")
        if not sid or str(sid) not in earlier_session_ids:
            continue
        ex_id = row.get("exercise_id")
        if not ex_id:
            continue
        ex_key = str(ex_id)
        est = estimate_1rm(float(row.get("weight_kg") or 0.0), int(row.get("reps") or 0))
        if ex_key not in earlier_best or est > earlier_best[ex_key]:
            earlier_best[ex_key] = est

    return sorted(
        ex_key
        for ex_key, best in current_best.items()
        if ex_key in earlier_best and best > earlier_best[ex_key]
    )


async def get_workout_detail(
    supabase_client: AsyncClient,
    user_id: str,
    session_id: str,
) -> dict[str, Any] | None:
    """Load one workout session with routine name, logged sets, feedback, and record exercises."""
    sess_res = await (
        supabase_client.table("workout_sessions")
        .select("*")
        .eq("user_id", user_id)
        .eq("id", session_id)
        .execute()
    )
    if not sess_res.data:
        return None

    session = dict(sess_res.data[0])
    sets_res = await (
        supabase_client.table("workout_sets_logged")
        .select("*")
        .eq("user_id", user_id)
        .eq("session_id", session_id)
        .execute()
    )
    sets = sort_sets_logged(sets_res.data or [])

    fb_res = await (
        supabase_client.table("workout_feedback")
        .select("rpe, rpe_descriptor, private_note")
        .eq("user_id", user_id)
        .eq("session_id", session_id)
        .execute()
    )
    fb = fb_res.data[0] if fb_res.data else None

    routine_id = session.get("routine_id")
    routine_names = await fetch_routine_names(supabase_client, user_id, [routine_id])
    record_exercise_ids = await compute_record_exercise_ids(
        supabase_client, user_id, session, sets
    )

    session["routine_name"] = routine_names.get(str(routine_id)) if routine_id else None
    session["duration_minutes"] = compute_duration_minutes(
        session["start_time"], session.get("end_time")
    )
    session["sets"] = sets
    session["effort"] = fb.get("rpe") if fb else None
    session["effort_label"] = fb.get("rpe_descriptor") if fb else None
    session["private_note"] = fb.get("private_note") if fb else None
    session["record_exercise_ids"] = record_exercise_ids
    return session
