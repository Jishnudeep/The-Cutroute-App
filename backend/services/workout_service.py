import logging
from datetime import date, datetime, timedelta, timezone
from typing import Any
from fastapi import HTTPException, status
from supabase import AsyncClient

from backend.services.query import MAX_QUERY_ROWS, fetch_all_rows
from backend.services.workout_stats import (
    estimate_1rm,
    filter_counted_sessions_and_sets,
    session_volume,
    top_weight_and_reps,
)

logger = logging.getLogger("cutroute.workouts")

__all__ = [
    "MAX_QUERY_ROWS",
    "fetch_all_rows",
    "parse_datetime",
    "sort_sets_logged",
    "compute_duration_minutes",
    "fetch_routine_names",
    "filter_counted_completed_sessions",
    "compute_record_exercise_ids",
    "get_workout_detail",
    "compute_workout_stats",
    "build_lifts_list",
    "update_logged_set",
    "delete_logged_set",
]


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


SESSION_ID_BATCH_SIZE = 100


async def filter_counted_completed_sessions(
    supabase_client: AsyncClient,
    user_id: str,
    sessions: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    """Return completed sessions from ``sessions`` that have at least one completed set."""
    completed_sessions = [s for s in sessions if s.get("status") == "completed"]
    if not completed_sessions:
        return []
    completed_ids = sorted(
        {str(s["id"]) for s in completed_sessions if s.get("id") is not None}
    )
    if not completed_ids:
        return []
    completed_sets: list[dict[str, Any]] = []
    for i in range(0, len(completed_ids), SESSION_ID_BATCH_SIZE):
        batch = completed_ids[i : i + SESSION_ID_BATCH_SIZE]
        batch_rows = await fetch_all_rows(
            lambda b=batch: (
                supabase_client.table("workout_sets_logged")
                .select("id, session_id, completed")
                .eq("user_id", user_id)
                .eq("completed", True)
                .in_("session_id", b)
                .order("id")
            )
        )
        completed_sets.extend(batch_rows)
    active_sessions, _ = filter_counted_sessions_and_sets(
        completed_sessions, completed_sets
    )
    return active_sessions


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


async def compute_workout_stats(
    supabase_client: AsyncClient,
    user_id: str,
    *,
    today: date,
    weeks: int,
) -> dict[str, Any]:
    """Compute weekly training stats, last 7 days totals, muscle volume, and first workout date."""
    completed_sessions = await fetch_all_rows(
        lambda: (
            supabase_client.table("workout_sessions")
            .select("id, start_time, end_time, status, local_date")
            .eq("user_id", user_id)
            .eq("status", "completed")
            .order("local_date")
            .order("id")
        )
    )
    completed_sets = await fetch_all_rows(
        lambda: (
            supabase_client.table("workout_sets_logged")
            .select("id, session_id, exercise_id, reps, weight_kg, completed")
            .eq("user_id", user_id)
            .eq("completed", True)
            .order("id")
        )
    )
    exercises = await fetch_all_rows(
        lambda: (
            supabase_client.table("exercises")
            .select("id, muscle_group")
            .eq("user_id", user_id)
            .order("id")
        )
    )
    muscle_by_exercise = {
        str(ex["id"]): str(ex["muscle_group"])
        for ex in exercises
        if ex.get("id") and ex.get("muscle_group")
    }

    active_sessions, sets_by_session = filter_counted_sessions_and_sets(
        completed_sessions, completed_sets
    )

    current_monday = today - timedelta(days=today.weekday())
    week_starts = [
        current_monday - timedelta(days=7 * (weeks - 1 - i))
        for i in range(weeks)
    ]
    week_buckets: dict[date, dict[str, Any]] = {
        ws: {
            "week_start": ws.isoformat(),
            "volume_kg": 0.0,
            "sets": 0,
            "minutes": 0,
            "sessions": 0,
        }
        for ws in week_starts
    }

    last_7_start = today - timedelta(days=6)
    last_28_start = today - timedelta(days=27)
    last_7_totals = {"volume_kg": 0.0, "sets": 0, "minutes": 0, "sessions": 0}
    sets_7d_by_muscle: dict[str, int] = {}
    sets_28d_by_muscle: dict[str, int] = {}
    first_workout_date: date | None = None

    for sess in active_sessions:
        raw_ld = sess.get("local_date")
        if not raw_ld:
            continue
        ld = date.fromisoformat(str(raw_ld))
        if first_workout_date is None or ld < first_workout_date:
            first_workout_date = ld

        sid = str(sess["id"])
        s_sets = sets_by_session.get(sid, [])
        vol = session_volume(s_sets)
        set_count = len(s_sets)
        minutes = compute_duration_minutes(sess["start_time"], sess.get("end_time")) or 0

        ws = ld - timedelta(days=ld.weekday())
        if ws in week_buckets:
            bucket = week_buckets[ws]
            bucket["volume_kg"] += vol
            bucket["sets"] += set_count
            bucket["minutes"] += minutes
            bucket["sessions"] += 1

        if last_7_start <= ld <= today:
            last_7_totals["volume_kg"] += vol
            last_7_totals["sets"] += set_count
            last_7_totals["minutes"] += minutes
            last_7_totals["sessions"] += 1
            for st in s_sets:
                ex_id = st.get("exercise_id")
                muscle = muscle_by_exercise.get(str(ex_id)) if ex_id else None
                if muscle:
                    sets_7d_by_muscle[muscle] = sets_7d_by_muscle.get(muscle, 0) + 1

        if last_28_start <= ld <= today:
            for st in s_sets:
                ex_id = st.get("exercise_id")
                muscle = muscle_by_exercise.get(str(ex_id)) if ex_id else None
                if muscle:
                    sets_28d_by_muscle[muscle] = sets_28d_by_muscle.get(muscle, 0) + 1

    weeks_out = [
        {**week_buckets[ws], "volume_kg": round(week_buckets[ws]["volume_kg"], 2)}
        for ws in week_starts
    ]
    last_7_totals["volume_kg"] = round(last_7_totals["volume_kg"], 2)

    has_4w_baseline = (
        first_workout_date is not None and (today - first_workout_date).days >= 28
    )
    all_muscles = set(sets_7d_by_muscle.keys()) | set(sets_28d_by_muscle.keys())
    muscles_out: list[dict[str, Any]] = []
    for muscle in all_muscles:
        s7 = sets_7d_by_muscle.get(muscle, 0)
        avg4 = round(sets_28d_by_muscle.get(muscle, 0) / 4.0, 1) if has_4w_baseline else None
        if s7 > 0 or (avg4 is not None and avg4 > 0):
            muscles_out.append({
                "muscle_group": muscle,
                "sets_7d": s7,
                "avg_sets_4w": avg4,
            })

    muscles_out.sort(
        key=lambda m: (
            -m["sets_7d"],
            -(m["avg_sets_4w"] if m["avg_sets_4w"] is not None else -1.0),
            m["muscle_group"],
        )
    )

    return {
        "weeks": weeks_out,
        "last_7_days": last_7_totals,
        "muscles": muscles_out,
        "first_workout_date": first_workout_date.isoformat() if first_workout_date else None,
    }


async def build_lifts_list(
    supabase_client: AsyncClient,
    user_id: str,
    *,
    today: date,
) -> list[dict[str, Any]]:
    """Build the lifts list across all exercises with one paged query per table."""
    exercises = await fetch_all_rows(
        lambda: (
            supabase_client.table("exercises")
            .select("id, name, muscle_group")
            .eq("user_id", user_id)
            .order("id")
        )
    )
    exercise_by_id = {
        str(ex["id"]): ex for ex in exercises if ex.get("id")
    }
    if not exercise_by_id:
        return []

    completed_sessions = await fetch_all_rows(
        lambda: (
            supabase_client.table("workout_sessions")
            .select("id, start_time, local_date")
            .eq("user_id", user_id)
            .eq("status", "completed")
            .order("start_time")
            .order("id")
        )
    )
    session_by_id = {
        str(s["id"]): s for s in completed_sessions if s.get("id")
    }

    all_sets = await fetch_all_rows(
        lambda: (
            supabase_client.table("workout_sets_logged")
            .select("id, session_id, exercise_id, reps, weight_kg, logged_at")
            .eq("user_id", user_id)
            .order("logged_at")
            .order("id")
        )
    )

    # Track bodyweight across all logged sets (all time) per existing exercise.
    has_nonzero_weight: set[str] = set()
    sets_by_ex_and_sess: dict[str, dict[str, list[dict[str, Any]]]] = {}
    for row in all_sets:
        ex_id_raw = row.get("exercise_id")
        if not ex_id_raw:
            continue
        ex_id = str(ex_id_raw)
        if ex_id not in exercise_by_id:
            continue
        if float(row.get("weight_kg") or 0.0) != 0.0:
            has_nonzero_weight.add(ex_id)
        sid_raw = row.get("session_id")
        if not sid_raw:
            continue
        sid = str(sid_raw)
        if sid not in session_by_id:
            continue
        sets_by_ex_and_sess.setdefault(ex_id, {}).setdefault(sid, []).append(row)

    window_start = today - timedelta(days=399)
    lifts: list[tuple[float, str, dict[str, Any]]] = []
    for ex_id, by_sess in sets_by_ex_and_sess.items():
        if not by_sess:
            continue
        ordered_sessions = sorted(
            (session_by_id[sid] for sid in by_sess),
            key=lambda sess: parse_datetime(str(sess["start_time"])).timestamp(),
        )
        all_points: list[dict[str, Any]] = []
        recent_points: list[dict[str, Any]] = []
        for sess in ordered_sessions:
            sid = str(sess["id"])
            top_weight, top_reps = top_weight_and_reps(by_sess[sid])
            point = {
                "session_id": sid,
                "local_date": str(sess["local_date"]),
                "top_weight_kg": top_weight,
                "top_reps": top_reps,
            }
            all_points.append(point)
            if date.fromisoformat(str(sess["local_date"])) >= window_start:
                recent_points.append(point)

        points = recent_points if recent_points else [all_points[-1]]
        latest_ts = parse_datetime(str(ordered_sessions[-1]["start_time"])).timestamp()
        ex = exercise_by_id[ex_id]
        name = str(ex.get("name") or "")
        lifts.append(
            (
                latest_ts,
                name.lower(),
                {
                    "exercise_id": ex_id,
                    "name": name,
                    "muscle_group": str(ex.get("muscle_group") or ""),
                    "bodyweight": ex_id not in has_nonzero_weight,
                    "points": points,
                },
            )
        )

    lifts.sort(key=lambda item: (-item[0], item[1]))
    return [item[2] for item in lifts]


def _set_renumber_key(row: dict[str, Any]) -> tuple[int, bool, float, str]:
    """Order remaining sets by (set_number, logged_at), rows without logged_at last."""
    set_num = int(row.get("set_number") or 0)
    la = row.get("logged_at")
    row_id = str(row.get("id") or "")
    if la is None:
        return (set_num, True, 0.0, row_id)
    return (set_num, False, parse_datetime(str(la)).timestamp(), row_id)


async def _get_owned_workout_session(
    supabase_client: AsyncClient,
    user_id: str,
    session_id: str,
) -> dict[str, Any]:
    sess_res = await (
        supabase_client.table("workout_sessions")
        .select("*")
        .eq("user_id", user_id)
        .eq("id", session_id)
        .execute()
    )
    if not sess_res.data:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Workout not found",
        )
    return sess_res.data[0]


async def _get_owned_logged_set(
    supabase_client: AsyncClient,
    user_id: str,
    session_id: str,
    set_id: str,
) -> dict[str, Any]:
    set_res = await (
        supabase_client.table("workout_sets_logged")
        .select("*")
        .eq("user_id", user_id)
        .eq("session_id", session_id)
        .eq("id", set_id)
        .execute()
    )
    if not set_res.data:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Set not found",
        )
    return set_res.data[0]


async def update_logged_set(
    supabase_client: AsyncClient,
    user_id: str,
    session_id: str,
    set_id: str,
    *,
    reps: int | None,
    weight_kg: float | None,
) -> dict[str, Any]:
    """Update reps and/or weight_kg on an owned logged set in an active or completed workout."""
    session = await _get_owned_workout_session(supabase_client, user_id, session_id)
    session_status = session.get("status")
    if session_status not in ("in_progress", "completed"):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="This workout was cancelled, so its sets can't be changed",
        )

    updates: dict[str, Any] = {}
    if reps is not None:
        updates["reps"] = reps
    if weight_kg is not None:
        updates["weight_kg"] = weight_kg
    if not updates:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Provide reps or weight_kg.",
        )

    await _get_owned_logged_set(supabase_client, user_id, session_id, set_id)

    upd_res = await (
        supabase_client.table("workout_sets_logged")
        .update(updates)
        .eq("user_id", user_id)
        .eq("session_id", session_id)
        .eq("id", set_id)
        .execute()
    )
    if not upd_res.data:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Set not found",
        )
    return upd_res.data[0]


async def delete_logged_set(
    supabase_client: AsyncClient,
    user_id: str,
    session_id: str,
    set_id: str,
) -> list[dict[str, Any]]:
    """Delete an owned logged set from an in-progress workout and renumber that exercise's remaining sets."""
    session = await _get_owned_workout_session(supabase_client, user_id, session_id)
    session_status = session.get("status")
    if session_status != "in_progress":
        detail = (
            "This workout is finished, so its sets can't be deleted"
            if session_status == "completed"
            else "This workout was cancelled, so its sets can't be deleted"
        )
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=detail,
        )

    existing_set = await _get_owned_logged_set(supabase_client, user_id, session_id, set_id)
    exercise_id = existing_set["exercise_id"]

    del_res = await (
        supabase_client.table("workout_sets_logged")
        .delete()
        .eq("user_id", user_id)
        .eq("session_id", session_id)
        .eq("id", set_id)
        .execute()
    )
    if not del_res.data:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Set not found",
        )

    remaining_res = await (
        supabase_client.table("workout_sets_logged")
        .select("*")
        .eq("user_id", user_id)
        .eq("session_id", session_id)
        .eq("exercise_id", exercise_id)
        .execute()
    )
    remaining = sorted(remaining_res.data or [], key=_set_renumber_key)

    result: list[dict[str, Any]] = []
    for new_number, row in enumerate(remaining, start=1):
        if row.get("set_number") != new_number:
            upd_res = await (
                supabase_client.table("workout_sets_logged")
                .update({"set_number": new_number})
                .eq("user_id", user_id)
                .eq("session_id", session_id)
                .eq("id", row["id"])
                .execute()
            )
            if upd_res.data:
                result.append(upd_res.data[0])
            else:
                logger.warning(
                    "Set vanished while renumbering in session %s for user %s",
                    session_id,
                    user_id,
                )
        else:
            result.append(row)
    return result
