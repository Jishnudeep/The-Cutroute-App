from datetime import date as date_type, datetime, timedelta, timezone
from typing import Any
from supabase import AsyncClient

from backend.schemas.common import Goal, ReviewType
from backend.services.dates import local_day_end_utc
from backend.services.dropsets import drop_index_of, group_dropsets, main_sets_only
from backend.services.workout_stats import filter_counted_sessions_and_sets, session_volume

# PostgREST caps responses at 1,000 rows per request, so history queries order newest-first within this limit.
MAX_HISTORY_ROWS = 1000

_GOAL_LABELS: dict[str, str] = {
    Goal.LOSE_FAT.value: "Lose fat",
    Goal.LOSE_WEIGHT.value: "Lose weight",
    Goal.HYPERTROPHY.value: "Build muscle",
    Goal.MAINTENANCE.value: "Stay where I am",
}


class InsufficientDataError(ValueError):
    """Raised with a plain-language 422 message when there is too little data to review."""


def _clean_num(val: float | int) -> int | float:
    """Keep whole numbers as int (62, not 62.0) and others to one decimal place."""
    rounded = round(float(val), 1)
    if rounded == 0:
        return 0
    if rounded.is_integer():
        return int(rounded)
    return rounded


def _parse_dt(value: Any) -> datetime | None:
    if value is None:
        return None
    if isinstance(value, datetime):
        dt = value
    else:
        dt = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def _goal_label(goal: str | None) -> str | None:
    if not goal:
        return None
    return _GOAL_LABELS.get(goal, goal.replace("_", " "))


def _build_set_summary(sets: list[dict[str, Any]]) -> tuple[list[dict[str, Any]], int | float | None, int | float]:
    formatted_sets: list[dict[str, Any]] = []
    weights: list[float] = []
    total_lifted = 0.0
    for s in sets:
        reps = s.get("reps")
        weight = s.get("weight_kg")
        if reps is not None and weight is not None:
            total_lifted += int(reps) * float(weight)

    for main_set, drops in group_dropsets(sets):
        reps = main_set.get("reps")
        weight = main_set.get("weight_kg")
        clean_weight = _clean_num(weight) if weight is not None else None
        entry: dict[str, Any] = {
            "reps": int(reps) if reps is not None else None,
            "weight_kg": clean_weight,
        }
        if drops:
            entry["drops"] = [
                {
                    "reps": int(d["reps"]) if d.get("reps") is not None else None,
                    "weight_kg": _clean_num(d["weight_kg"]) if d.get("weight_kg") is not None else None,
                }
                for d in drops
            ]
        formatted_sets.append(entry)
        if weight is not None:
            weights.append(float(weight))

    heaviest = _clean_num(max(weights)) if weights else None
    return formatted_sets, heaviest, _clean_num(total_lifted)


async def _build_daily_workout_snapshot(
    supabase_client: AsyncClient,
    user_id: str,
    target_date: date_type,
    day_word: str,
    tz_name: str = "UTC",
) -> dict[str, Any]:
    target_str = target_date.isoformat()

    today_sess_res = await (
        supabase_client.table("workout_sessions")
        .select("id, routine_id, start_time, end_time, status, local_date")
        .eq("user_id", user_id)
        .eq("local_date", target_str)
        .order("start_time")
        .execute()
    )
    today_sessions = today_sess_res.data or []
    has_in_progress = any(s.get("status") == "in_progress" for s in today_sessions)

    today_completed = sorted(
        [s for s in today_sessions if s.get("status") == "completed"],
        key=lambda s: (_parse_dt(s.get("start_time")) or datetime.min.replace(tzinfo=timezone.utc), str(s["id"])),
    )

    if not today_completed:
        if has_in_progress:
            raise InsufficientDataError("Finish your workout first, then come back for a review.")
        raise InsufficientDataError(f"No workouts logged {day_word}. Log one, then come back for a review.")

    today_ids = [str(s["id"]) for s in today_completed]
    today_sets_res = await (
        supabase_client.table("workout_sets_logged")
        .select("session_id, exercise_id, exercise_name, set_number, drop_index, superset_group, reps, weight_kg, completed, logged_at, created_at")
        .eq("user_id", user_id)
        .in_("session_id", today_ids)
        .execute()
    )
    today_sets_by_session: dict[str, list[dict[str, Any]]] = {}
    today_exercise_ids: set[str] = set()
    for s in today_sets_res.data or []:
        if s.get("completed") is not True:
            continue
        sid = str(s["session_id"])
        today_sets_by_session.setdefault(sid, []).append(s)
        if s.get("exercise_id"):
            today_exercise_ids.add(str(s["exercise_id"]))

    active_sessions = [s for s in today_completed if today_sets_by_session.get(str(s["id"]))]
    if not active_sessions:
        if has_in_progress:
            raise InsufficientDataError("Finish your workout first, then come back for a review.")
        raise InsufficientDataError(f"No workouts logged {day_word}. Log one, then come back for a review.")

    active_ids = [str(s["id"]) for s in active_sessions]

    routine_ids = list({str(s["routine_id"]) for s in active_sessions if s.get("routine_id")})
    routines_by_id: dict[str, str] = {}
    if routine_ids:
        r_res = await (
            supabase_client.table("routines")
            .select("id, name")
            .eq("user_id", user_id)
            .in_("id", routine_ids)
            .execute()
        )
        routines_by_id = {str(r["id"]): r["name"] for r in (r_res.data or []) if r.get("name")}

    # Never select private_note or * from workout_feedback.
    fb_res = await (
        supabase_client.table("workout_feedback")
        .select("session_id, rpe, rpe_descriptor")
        .eq("user_id", user_id)
        .in_("session_id", active_ids)
        .execute()
    )
    feedback_by_session = {str(fb["session_id"]): fb for fb in (fb_res.data or [])}

    # Read history newest first within PostgREST's 1,000-row cap for "last time" lookups.
    completed_by_id: dict[str, dict[str, Any]] = {str(s["id"]): s for s in active_sessions}
    hist_sess_res = await (
        supabase_client.table("workout_sessions")
        .select("id, routine_id, start_time, end_time, status, local_date")
        .eq("user_id", user_id)
        .eq("status", "completed")
        .lte("local_date", target_str)
        .order("local_date", desc=True)
        .order("start_time", desc=True)
        .limit(MAX_HISTORY_ROWS)
        .execute()
    )
    for s in hist_sess_res.data or []:
        completed_by_id.setdefault(str(s["id"]), s)

    history_sets_by_ex_session: dict[tuple[str, str], list[dict[str, Any]]] = {}
    today_id_set = set(active_ids)
    for sid in active_ids:
        for s in today_sets_by_session.get(sid, []):
            ex_id = s.get("exercise_id")
            if ex_id:
                history_sets_by_ex_session.setdefault((str(ex_id), sid), []).append(s)

    if today_exercise_ids and len(completed_by_id) > 1:
        day_end_utc = local_day_end_utc(target_date, tz_name)
        hist_res = await (
            supabase_client.table("workout_sets_logged")
            .select("session_id, exercise_id, set_number, drop_index, reps, weight_kg, completed, logged_at, created_at")
            .eq("user_id", user_id)
            .in_("exercise_id", list(today_exercise_ids))
            .eq("completed", True)
            .lte("logged_at", day_end_utc.isoformat())
            .order("logged_at", desc=True)
            .limit(MAX_HISTORY_ROWS)
            .execute()
        )
        for s in hist_res.data or []:
            if s.get("completed") is not True:
                continue
            sid = str(s.get("session_id") or "")
            ex_id = s.get("exercise_id")
            if sid and sid not in today_id_set and sid in completed_by_id and ex_id:
                history_sets_by_ex_session.setdefault((str(ex_id), sid), []).append(s)

    cardio_res = await (
        supabase_client.table("cardio_sessions")
        .select("activity_type, type, intensity, duration_minutes, calories_burned, distance_km, created_at")
        .eq("user_id", user_id)
        .eq("date", target_str)
        .order("created_at")
        .execute()
    )

    sessions_out: list[dict[str, Any]] = []
    day_minutes_values: list[int] = []
    day_exercise_keys: set[tuple[str, str]] = set()
    day_total_sets = 0
    day_total_lifted = 0.0

    for sess in active_sessions:
        sid = str(sess["id"])
        cur_start = _parse_dt(sess.get("start_time"))
        cur_end = _parse_dt(sess.get("end_time"))
        minutes = max(0, round((cur_end - cur_start).total_seconds() / 60)) if (cur_start and cur_end) else None
        if minutes is not None:
            day_minutes_values.append(minutes)

        fb = feedback_by_session.get(sid)
        sess_sets = sorted(
            today_sets_by_session[sid],
            key=lambda s: (str(s.get("logged_at") or s.get("created_at") or ""), int(s.get("set_number") or 0), drop_index_of(s)),
        )

        # Group by exercise in order of first appearance.
        exercise_order: list[tuple[str, str]] = []
        grouped_sets: dict[tuple[str, str], list[dict[str, Any]]] = {}
        exercise_names: dict[tuple[str, str], str] = {}
        for s in sess_sets:
            ex_id = s.get("exercise_id")
            ex_name = str(s.get("exercise_name") or "Exercise")
            key = ("id", str(ex_id)) if ex_id else ("name", ex_name)
            if key not in grouped_sets:
                exercise_order.append(key)
                grouped_sets[key] = []
                exercise_names[key] = ex_name
            grouped_sets[key].append(s)

        groups_by_key: dict[tuple[str, str], set[int]] = {
            key: {
                int(s["superset_group"])
                for s in grouped_sets[key]
                if s.get("superset_group") is not None
            }
            for key in exercise_order
        }

        exercises_out: list[dict[str, Any]] = []
        sess_total_sets = 0
        sess_total_lifted = 0.0

        for key in exercise_order:
            ex_sets = sorted(
                grouped_sets[key],
                key=lambda s: (int(s.get("set_number") or 0), str(s.get("logged_at") or s.get("created_at") or ""), drop_index_of(s)),
            )
            sets_formatted, heaviest, total_lifted = _build_set_summary(ex_sets)
            sess_total_sets += len(sets_formatted)
            sess_total_lifted += float(total_lifted)

            last_time_out: dict[str, Any] | None = None
            if key[0] == "id" and cur_start is not None:
                ex_id_str = key[1]
                best_prev_sess: dict[str, Any] | None = None
                best_prev_start: datetime | None = None
                for (h_ex, h_sid), h_sets in history_sets_by_ex_session.items():
                    if h_ex != ex_id_str or h_sid == sid or not h_sets:
                        continue
                    prev_sess = completed_by_id.get(h_sid)
                    if not prev_sess:
                        continue
                    prev_start = _parse_dt(prev_sess.get("start_time"))
                    if prev_start is None or prev_start >= cur_start:
                        continue
                    if best_prev_start is None or prev_start > best_prev_start:
                        best_prev_start = prev_start
                        best_prev_sess = prev_sess

                if best_prev_sess is not None:
                    prev_sid = str(best_prev_sess["id"])
                    prev_sets = sorted(
                        history_sets_by_ex_session[(ex_id_str, prev_sid)],
                        key=lambda s: (int(s.get("set_number") or 0), str(s.get("logged_at") or s.get("created_at") or ""), drop_index_of(s)),
                    )
                    prev_formatted, prev_heaviest, prev_total = _build_set_summary(prev_sets)
                    prev_local = date_type.fromisoformat(str(best_prev_sess["local_date"]))
                    days_before = (target_date - prev_local).days
                    heaviest_diff = (
                        _clean_num(float(heaviest) - float(prev_heaviest))
                        if (heaviest is not None and prev_heaviest is not None)
                        else None
                    )
                    total_diff = _clean_num(float(total_lifted) - float(prev_total))
                    last_time_out = {
                        "days_before": days_before,
                        "sets": prev_formatted,
                        "heaviest_weight_kg": prev_heaviest,
                        "total_lifted_kg": prev_total,
                        "heaviest_weight_diff_kg": heaviest_diff,
                        "total_lifted_diff_kg": total_diff,
                    }

            ex_entry: dict[str, Any] = {
                "name": exercise_names[key],
                "sets": sets_formatted,
                "sets_count": len(sets_formatted),
                "heaviest_weight_kg": heaviest,
                "total_lifted_kg": total_lifted,
                "last_time": last_time_out,
            }
            my_groups = groups_by_key[key]
            superset_with = [
                exercise_names[other_key]
                for other_key in exercise_order
                if other_key != key and my_groups and (my_groups & groups_by_key[other_key])
            ]
            if superset_with:
                ex_entry["superset_with"] = superset_with
            exercises_out.append(ex_entry)

        day_exercise_keys.update(exercise_order)
        day_total_sets += sess_total_sets
        day_total_lifted += sess_total_lifted
        routine_id = sess.get("routine_id")
        sessions_out.append(
            {
                "routine_name": routines_by_id.get(str(routine_id)) if routine_id else None,
                "minutes": minutes,
                "effort_rating": fb.get("rpe") if fb else None,
                "effort_words": fb.get("rpe_descriptor") if fb else None,
                "exercises": exercises_out,
                "totals": {
                    "exercises": len(exercises_out),
                    "sets": sess_total_sets,
                    "total_lifted_kg": _clean_num(sess_total_lifted),
                },
            }
        )

    cardio_out = [
        {
            "activity_type": c.get("activity_type") or c.get("type"),
            "intensity": c.get("intensity"),
            "duration_minutes": int(c["duration_minutes"]),
            "calories_burned": int(c["calories_burned"]) if c.get("calories_burned") is not None else None,
            "distance_km": _clean_num(c["distance_km"]) if c.get("distance_km") is not None else None,
        }
        for c in (cardio_res.data or [])
    ]

    day_totals: dict[str, Any] = {
        "sessions": len(sessions_out),
        "minutes": sum(day_minutes_values) if day_minutes_values else None,
        "exercises": len(day_exercise_keys),
        "sets": day_total_sets,
        "total_lifted_kg": _clean_num(day_total_lifted),
    }
    if cardio_out:
        day_totals["cardio_sessions"] = len(cardio_out)
        day_totals["cardio_minutes"] = sum(c["duration_minutes"] for c in cardio_out)

    snapshot: dict[str, Any] = {
        "date": target_str,
        "weekday": target_date.strftime("%A"),
        "sessions": sessions_out,
        "totals": day_totals,
        "cardio": cardio_out,
    }
    if any(s["effort_rating"] is not None for s in sessions_out):
        snapshot["effort_scale_max"] = 10
    return snapshot


def _target_diff(target: int | float | None, consumed: float | int) -> dict[str, Any] | None:
    if target is None:
        return None
    diff = float(target) - float(consumed)
    if diff >= 0:
        return {"target": _clean_num(target), "left": _clean_num(diff), "over": None}
    return {"target": _clean_num(target), "left": None, "over": _clean_num(-diff)}


async def _build_daily_meal_snapshot(
    supabase_client: AsyncClient,
    user_id: str,
    target_date: date_type,
    day_word: str,
) -> dict[str, Any]:
    target_str = target_date.isoformat()
    meals_res = await (
        supabase_client.table("meals")
        .select("name, meal_type, calories, protein_g, carbs_g, fat_g, fiber_g, source, logged_at, created_at")
        .eq("user_id", user_id)
        .eq("date", target_str)
        .order("logged_at")
        .order("created_at")
        .execute()
    )
    meals = meals_res.data or []
    if not meals:
        raise InsufficientDataError(f"No meals logged {day_word}. Log one, then come back for a review.")

    prof_res = await (
        supabase_client.table("profiles")
        .select("goal, daily_calorie_target, daily_protein_target_g, daily_carbs_target_g, daily_fat_target_g")
        .eq("id", user_id)
        .execute()
    )
    profile = prof_res.data[0] if prof_res.data else {}

    meals_out: list[dict[str, Any]] = []
    total_cal = 0
    total_pro = 0.0
    total_carbs = 0.0
    total_fat = 0.0
    fiber_values: list[float] = []
    estimated_count = 0

    for m in meals:
        cal = int(m.get("calories") or 0)
        pro = float(m.get("protein_g") or 0.0)
        carbs = float(m.get("carbs_g") or 0.0)
        fat = float(m.get("fat_g") or 0.0)
        fiber = m.get("fiber_g")
        is_est = m.get("source") in ("photo", "text")

        total_cal += cal
        total_pro += pro
        total_carbs += carbs
        total_fat += fat
        if fiber is not None:
            fiber_values.append(float(fiber))
        if is_est:
            estimated_count += 1

        meals_out.append(
            {
                "name": m["name"],
                "meal_type": m.get("meal_type"),
                "calories": cal,
                "protein_g": _clean_num(m["protein_g"]) if m.get("protein_g") is not None else None,
                "carbs_g": _clean_num(m["carbs_g"]) if m.get("carbs_g") is not None else None,
                "fat_g": _clean_num(m["fat_g"]) if m.get("fat_g") is not None else None,
                "fiber_g": _clean_num(fiber) if fiber is not None else None,
                "is_estimate": is_est,
            }
        )

    target_keys = (
        ("calories", "daily_calorie_target", total_cal),
        ("protein_g", "daily_protein_target_g", total_pro),
        ("carbs_g", "daily_carbs_target_g", total_carbs),
        ("fat_g", "daily_fat_target_g", total_fat),
    )
    targets_out: dict[str, Any] | None = None
    if any(profile.get(col) is not None for _, col, _ in target_keys):
        targets_out = {
            out_key: _target_diff(profile.get(col), consumed)
            for out_key, col, consumed in target_keys
        }

    return {
        "date": target_str,
        "weekday": target_date.strftime("%A"),
        "meals": meals_out,
        "totals": {
            "meals": len(meals),
            "calories": total_cal,
            "protein_g": _clean_num(total_pro),
            "carbs_g": _clean_num(total_carbs),
            "fat_g": _clean_num(total_fat),
            "fiber_g": _clean_num(sum(fiber_values)) if fiber_values else None,
        },
        "estimated_meals": estimated_count,
        "goal": _goal_label(profile.get("goal")),
        "targets": targets_out,
    }


async def _build_weekly_snapshot(
    supabase_client: AsyncClient,
    user_id: str,
    target_date: date_type,
) -> dict[str, Any]:
    window_days = [target_date - timedelta(days=offset) for offset in range(6, -1, -1)]
    start_str = window_days[0].isoformat()
    end_str = target_date.isoformat()

    sess_res = await (
        supabase_client.table("workout_sessions")
        .select("id, status, local_date")
        .eq("user_id", user_id)
        .eq("status", "completed")
        .gte("local_date", start_str)
        .lte("local_date", end_str)
        .execute()
    )
    completed_sessions = sess_res.data or []
    completed_ids = [str(s["id"]) for s in completed_sessions]

    raw_sets: list[dict[str, Any]] = []
    if completed_ids:
        sets_res = await (
            supabase_client.table("workout_sets_logged")
            .select("session_id, reps, weight_kg, completed, drop_index")
            .eq("user_id", user_id)
            .in_("session_id", completed_ids)
            .execute()
        )
        raw_sets = sets_res.data or []

    active_sessions, sets_by_session = filter_counted_sessions_and_sets(completed_sessions, raw_sets)
    active_session_ids = [str(s["id"]) for s in active_sessions]

    feedback_by_session: dict[str, int] = {}
    if active_session_ids:
        # Never select private_note or * from workout_feedback.
        fb_res = await (
            supabase_client.table("workout_feedback")
            .select("session_id, rpe")
            .eq("user_id", user_id)
            .in_("session_id", active_session_ids)
            .execute()
        )
        for fb in fb_res.data or []:
            if fb.get("rpe") is not None:
                feedback_by_session[str(fb["session_id"])] = int(fb["rpe"])

    meals_res = await (
        supabase_client.table("meals")
        .select("date, calories, protein_g")
        .eq("user_id", user_id)
        .gte("date", start_str)
        .lte("date", end_str)
        .execute()
    )
    cardio_res = await (
        supabase_client.table("cardio_sessions")
        .select("date, duration_minutes")
        .eq("user_id", user_id)
        .gte("date", start_str)
        .lte("date", end_str)
        .execute()
    )
    steps_res = await (
        supabase_client.table("steps")
        .select("date, step_count")
        .eq("user_id", user_id)
        .gte("date", start_str)
        .lte("date", end_str)
        .execute()
    )
    weight_res = await (
        supabase_client.table("body_weight_log")
        .select("date, weight_kg")
        .eq("user_id", user_id)
        .gte("date", start_str)
        .lte("date", end_str)
        .execute()
    )

    sessions_by_day: dict[str, list[dict[str, Any]]] = {}
    for s in active_sessions:
        sessions_by_day.setdefault(str(s["local_date"]), []).append(s)

    meals_by_day: dict[str, list[dict[str, Any]]] = {}
    for m in meals_res.data or []:
        meals_by_day.setdefault(str(m["date"]), []).append(m)

    cardio_by_day: dict[str, list[dict[str, Any]]] = {}
    for c in cardio_res.data or []:
        cardio_by_day.setdefault(str(c["date"]), []).append(c)

    steps_by_day = {str(st["date"]): int(st["step_count"]) for st in (steps_res.data or []) if st.get("step_count") is not None}
    weight_by_day = {str(w["date"]): _clean_num(w["weight_kg"]) for w in (weight_res.data or []) if w.get("weight_kg") is not None}

    days_out: list[dict[str, Any]] = []
    active_day_count = 0
    workout_days = 0
    meal_days = 0
    cardio_days = 0
    step_days = 0
    weight_days = 0

    total_workouts = 0
    total_sets = 0
    total_lifted = 0.0
    total_meals = 0
    total_calories = 0
    total_protein = 0.0
    total_cardio_min = 0
    total_steps = 0
    ordered_weights: list[int | float] = []

    for d in window_days:
        d_str = d.isoformat()
        day_sess = sessions_by_day.get(d_str, [])
        day_meals = meals_by_day.get(d_str, [])
        day_cardio = cardio_by_day.get(d_str, [])
        day_steps = steps_by_day.get(d_str)
        day_weight = weight_by_day.get(d_str)

        has_any = bool(day_sess or day_meals or day_cardio or day_steps is not None or day_weight is not None)
        if has_any:
            active_day_count += 1

        day_sets_count = 0
        day_lifted = 0.0
        day_efforts: list[int] = []
        for s in day_sess:
            sid = str(s["id"])
            s_sets = sets_by_session.get(sid, [])
            day_sets_count += len(main_sets_only(s_sets))
            day_lifted += session_volume(s_sets)
            if sid in feedback_by_session:
                day_efforts.append(feedback_by_session[sid])

        if day_sess:
            workout_days += 1
        total_workouts += len(day_sess)
        total_sets += day_sets_count
        total_lifted += day_lifted

        if day_meals:
            meal_days += 1
            d_meals_count: int | None = len(day_meals)
            d_cal: int | None = int(sum(int(m.get("calories") or 0) for m in day_meals))
            d_pro_sum = sum(float(m.get("protein_g") or 0.0) for m in day_meals)
            d_pro: int | float | None = _clean_num(d_pro_sum)
            total_meals += len(day_meals)
            total_calories += d_cal
            total_protein += d_pro_sum
        else:
            d_meals_count = None
            d_cal = None
            d_pro = None

        day_cardio_min = int(sum(int(c.get("duration_minutes") or 0) for c in day_cardio))
        if day_cardio:
            cardio_days += 1
        total_cardio_min += day_cardio_min

        if day_steps is not None:
            step_days += 1
            total_steps += day_steps

        if day_weight is not None:
            weight_days += 1
            ordered_weights.append(day_weight)

        days_out.append(
            {
                "date": d_str,
                "weekday": d.strftime("%A"),
                "workouts": len(day_sess),
                "sets": day_sets_count,
                "total_lifted_kg": _clean_num(day_lifted),
                "effort_ratings": day_efforts,
                "meals": d_meals_count,
                "calories": d_cal,
                "protein_g": d_pro,
                "cardio_minutes": day_cardio_min,
                "steps": day_steps,
                "weight_kg": day_weight,
            }
        )

    if active_day_count < 2:
        raise InsufficientDataError(
            "Not enough logged in the last 7 days. Log something on at least 2 days, then come back for a review."
        )

    prof_res = await (
        supabase_client.table("profiles")
        .select("goal, daily_calorie_target, daily_protein_target_g")
        .eq("id", user_id)
        .execute()
    )
    profile = prof_res.data[0] if prof_res.data else {}

    weight_summary: dict[str, Any] | None = None
    if len(ordered_weights) >= 2:
        first_w = ordered_weights[0]
        last_w = ordered_weights[-1]
        weight_summary = {
            "first_kg": first_w,
            "last_kg": last_w,
            "change_kg": _clean_num(float(last_w) - float(first_w)),
        }

    cal_target = profile.get("daily_calorie_target")
    pro_target = profile.get("daily_protein_target_g")
    avg_calories = _clean_num(total_calories / meal_days) if meal_days > 0 else None
    avg_protein = _clean_num(total_protein / meal_days) if meal_days > 0 else None
    avg_steps = _clean_num(total_steps / step_days) if step_days > 0 else None

    averages_vs_targets: dict[str, Any] | None = None
    if meal_days > 0 and (cal_target is not None or pro_target is not None):
        averages_vs_targets = {
            "calories": _target_diff(cal_target, avg_calories) if avg_calories is not None else None,
            "protein_g": _target_diff(pro_target, avg_protein) if avg_protein is not None else None,
        }

    weekly_snapshot: dict[str, Any] = {
        "date": end_str,
        "window_days": len(window_days),
        "days": days_out,
        "totals": {
            "workouts": total_workouts,
            "sets": total_sets,
            "total_lifted_kg": _clean_num(total_lifted),
            "meals": total_meals,
            "calories": total_calories,
            "protein_g": _clean_num(total_protein),
            "cardio_minutes": total_cardio_min,
            "steps": total_steps,
        },
        "days_with_entries": {
            "workouts": workout_days,
            "meals": meal_days,
            "cardio": cardio_days,
            "steps": step_days,
            "weight": weight_days,
            "any": active_day_count,
        },
        "days_without_entries": {
            "workouts": len(window_days) - workout_days,
            "meals": len(window_days) - meal_days,
            "cardio": len(window_days) - cardio_days,
            "steps": len(window_days) - step_days,
            "weight": len(window_days) - weight_days,
        },
        "averages": {
            "calories": avg_calories,
            "protein_g": avg_protein,
            "steps": avg_steps,
        },
        "averages_vs_targets": averages_vs_targets,
        "weight": weight_summary,
        "goal": _goal_label(profile.get("goal")),
        "daily_calorie_target": cal_target,
        "daily_protein_target_g": pro_target,
    }
    if any(d["effort_ratings"] for d in days_out):
        weekly_snapshot["effort_scale_max"] = 10
    return weekly_snapshot


async def build_review_snapshot(
    supabase_client: AsyncClient,
    *,
    user_id: str,
    review_type: ReviewType,
    target_date: date_type,
    local_today: date_type,
    tz_name: str = "UTC",
) -> dict[str, Any]:
    day_word = "today" if target_date >= local_today else "that day"
    if review_type == ReviewType.DAILY_WORKOUT:
        return await _build_daily_workout_snapshot(supabase_client, user_id, target_date, day_word, tz_name=tz_name)
    if review_type == ReviewType.DAILY_MEAL:
        return await _build_daily_meal_snapshot(supabase_client, user_id, target_date, day_word)
    return await _build_weekly_snapshot(supabase_client, user_id, target_date)
