import logging
from datetime import datetime, timezone
from typing import Any
from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from supabase import AsyncClient

from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.common import MuscleGroup
from backend.schemas.workouts import (
    FeedbackIn,
    FeedbackOut,
    FinishOut,
    MuscleRecoveryStateOut,
    SetIn,
    SetOut,
    SetPatch,
    WorkoutDetailOut,
    WorkoutSessionOut,
    WorkoutStart,
    WorkoutStatsOut,
)
from backend.services.dates import get_user_timezone, local_date, month_bounds, today_in, window_start_date
from backend.services.dropsets import drop_index_of, is_main_set, main_sets_only
from backend.services.idempotency import idempotent_insert
from backend.services.query import fetch_all_rows
from backend.services.recovery_service import (
    BASE_RECOVERY_HOURS,
    calculate_recovery,
    get_rpe_descriptor,
)
from backend.services.workout_service import (
    compute_duration_minutes,
    compute_workout_stats,
    delete_logged_set,
    fetch_routine_names,
    filter_counted_completed_sessions,
    get_workout_detail,
    parse_datetime,
    update_logged_set,
)
from backend.services.workout_stats import filter_counted_sessions_and_sets

logger = logging.getLogger("cutroute.workouts")

router = APIRouter(prefix="/api/workouts", tags=["workouts"])


@router.post("/start", response_model=WorkoutSessionOut)
async def start_workout(
    payload: WorkoutStart,
    response: Response,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    tz = await get_user_timezone(supabase_client, user_id)
    st = payload.start_time or datetime.now(timezone.utc)
    if st.tzinfo is None:
        st = st.replace(tzinfo=timezone.utc)
    else:
        st = st.astimezone(timezone.utc)

    ld = local_date(st, tz).isoformat()

    new_session = {
        "user_id": user_id,
        "routine_id": payload.routine_id,
        "client_id": payload.client_id,
        "start_time": st.isoformat(),
        "status": "in_progress",
        "local_date": ld,
    }
    session, status_code = await idempotent_insert(
        supabase_client,
        "workout_sessions",
        user_id,
        "client_id",
        payload.client_id or None,
        new_session,
        conflict_detail="A workout session with this client_id already exists.",
        failure_detail="Failed to start workout",
    )

    if status_code == status.HTTP_200_OK:
        sets_res = await (
            supabase_client.table("workout_sets_logged")
            .select("*")
            .eq("user_id", user_id)
            .eq("session_id", session["id"])
            .order("set_number")
            .order("drop_index")
            .execute()
        )
        session["sets"] = sets_res.data or []
    else:
        session["sets"] = []

    response.status_code = status_code
    return session


@router.get("/active", response_model=WorkoutSessionOut | None)
async def get_active_workout(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    res = await (
        supabase_client.table("workout_sessions")
        .select("*")
        .eq("user_id", user_id)
        .eq("status", "in_progress")
        .order("start_time", desc=True)
        .limit(1)
        .execute()
    )
    if not res.data:
        return None

    session = res.data[0]
    sets_res = await (
        supabase_client.table("workout_sets_logged")
        .select("*")
        .eq("user_id", user_id)
        .eq("session_id", session["id"])
        .order("set_number")
        .order("drop_index")
        .execute()
    )
    session["sets"] = sets_res.data or []
    return session


# Database stores weight_kg as numeric(5,1), so two-decimal inputs round by up to 0.05 kg.
_WEIGHT_MATCH_TOLERANCE_KG = 0.06


def _sets_match(stored: dict[str, Any], payload: SetIn) -> bool:
    stored_weight = stored.get("weight_kg")
    weight_matches = (
        stored_weight is not None
        and abs(float(stored_weight) - float(payload.weight_kg)) <= _WEIGHT_MATCH_TOLERANCE_KG
    )
    return (
        str(stored.get("exercise_id")) == str(payload.exercise_id)
        and stored.get("set_number") == payload.set_number
        and drop_index_of(stored) == payload.drop_index
        and stored.get("superset_group") == payload.superset_group
        and stored.get("reps") == payload.reps
        and weight_matches
        and stored.get("rest_seconds") == payload.rest_seconds
        and bool(stored.get("completed", True)) == bool(payload.completed)
    )


@router.post("/{id}/sets", response_model=SetOut)
async def log_set(
    id: str,
    payload: SetIn,
    response: Response,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]

    sess_res = await supabase_client.table("workout_sessions").select("*").eq("user_id", user_id).eq("id", id).execute()
    if not sess_res.data:
        raise HTTPException(status_code=404, detail="Workout session not found")
    session = sess_res.data[0]
    if session.get("status") != "in_progress":
        if payload.client_id:
            existing_set = await (
                supabase_client.table("workout_sets_logged")
                .select("*")
                .eq("user_id", user_id)
                .eq("client_id", payload.client_id)
                .execute()
            )
            if existing_set.data:
                stored = existing_set.data[0]
                if str(stored.get("session_id")) != id:
                    raise HTTPException(
                        status_code=status.HTTP_409_CONFLICT,
                        detail="That set belongs to another workout.",
                    )
                if session.get("status") == "completed" and _sets_match(stored, payload):
                    response.status_code = status.HTTP_200_OK
                    return stored
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Cannot log set to session with status {session.get('status')}",
        )

    ex_res = await (
        supabase_client.table("exercises")
        .select("*")
        .eq("user_id", user_id)
        .eq("id", payload.exercise_id)
        .execute()
    )
    if not ex_res.data:
        raise HTTPException(status_code=404, detail="Exercise not found in user's catalog")
    exercise = ex_res.data[0]

    if payload.drop_index > 0:
        main_res = await (
            supabase_client.table("workout_sets_logged")
            .select("id, client_id, drop_index")
            .eq("user_id", user_id)
            .eq("session_id", id)
            .eq("exercise_id", payload.exercise_id)
            .eq("set_number", payload.set_number)
            .execute()
        )
        has_other_main = any(
            is_main_set(r)
            and not (
                payload.client_id
                and r.get("client_id") is not None
                and str(r.get("client_id")) == str(payload.client_id)
            )
            for r in (main_res.data or [])
        )
        if not has_other_main:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Log the main set before its drop.",
            )

    set_data = {
        "user_id": user_id,
        "session_id": id,
        "client_id": payload.client_id,
        "exercise_id": payload.exercise_id,
        "exercise_name": exercise["name"],
        "set_number": payload.set_number,
        "drop_index": payload.drop_index,
        "superset_group": payload.superset_group,
        "reps": payload.reps,
        "weight_kg": payload.weight_kg,
        "rest_seconds": payload.rest_seconds,
        "completed": payload.completed,
        "logged_at": datetime.now(timezone.utc).isoformat(),
    }
    row, status_code = await idempotent_insert(
        supabase_client,
        "workout_sets_logged",
        user_id,
        "client_id",
        payload.client_id or None,
        set_data,
        conflict_detail="A set with this client_id already exists.",
        failure_detail="Failed to log set",
    )

    if status_code == status.HTTP_201_CREATED:
        response.status_code = status.HTTP_201_CREATED
        return row

    if str(row.get("session_id")) != id:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="That set belongs to another workout.",
        )

    if not _sets_match(row, payload):
        upd_res = await (
            supabase_client.table("workout_sets_logged")
            .update({
                "exercise_id": payload.exercise_id,
                "exercise_name": exercise["name"],
                "set_number": payload.set_number,
                "drop_index": payload.drop_index,
                "superset_group": payload.superset_group,
                "reps": payload.reps,
                "weight_kg": payload.weight_kg,
                "rest_seconds": payload.rest_seconds,
                "completed": payload.completed,
            })
            .eq("id", row["id"])
            .eq("user_id", user_id)
            .execute()
        )
        if not upd_res.data:
            raise HTTPException(status_code=404, detail="Set not found")
        row = upd_res.data[0]

    response.status_code = status.HTTP_200_OK
    return row


@router.patch("/{id}/sets/{set_id}", response_model=SetOut)
async def edit_set(
    id: str,
    set_id: str,
    payload: SetPatch,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    return await update_logged_set(
        supabase_client,
        current_user["user_id"],
        id,
        set_id,
        reps=payload.reps,
        weight_kg=payload.weight_kg,
    )


@router.delete("/{id}/sets/{set_id}", response_model=list[SetOut])
async def remove_set(
    id: str,
    set_id: str,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    return await delete_logged_set(
        supabase_client,
        current_user["user_id"],
        id,
        set_id,
    )


@router.put("/{id}/finish", response_model=FinishOut)
async def finish_workout(
    id: str,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    sess_res = await supabase_client.table("workout_sessions").select("*").eq("user_id", user_id).eq("id", id).execute()
    if not sess_res.data:
        raise HTTPException(status_code=404, detail="Workout not found")
    session = sess_res.data[0]

    if session.get("status") == "cancelled":
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Cannot finish a cancelled workout")

    sets_res = await (
        supabase_client.table("workout_sets_logged")
        .select("*")
        .eq("user_id", user_id)
        .eq("session_id", id)
        .order("set_number")
        .order("drop_index")
        .execute()
    )
    sets = sets_res.data or []
    completed_sets = [s for s in sets if s.get("completed") is True]
    sets_logged = len(main_sets_only(completed_sets))

    exercise_ids = list({s["exercise_id"] for s in completed_sets if s.get("exercise_id")})
    muscle_groups = []
    if exercise_ids:
        exs_res = await (
            supabase_client.table("exercises")
            .select("muscle_group")
            .eq("user_id", user_id)
            .in_("id", exercise_ids)
            .execute()
        )
        if exs_res.data:
            muscle_groups = sorted(list({e["muscle_group"] for e in exs_res.data if e.get("muscle_group")}))

    st = parse_datetime(str(session["start_time"]))

    if session.get("status") == "completed":
        et = parse_datetime(str(session["end_time"])) if session.get("end_time") else st
        duration_minutes = max(0, round((et - st).total_seconds() / 60))
        session["duration_minutes"] = duration_minutes
        session["sets"] = sets
        return FinishOut(
            session=WorkoutSessionOut(**session),
            sets_logged=sets_logged,
            duration_minutes=duration_minutes,
            muscle_groups=muscle_groups,
        )

    now = datetime.now(timezone.utc)
    duration_minutes = max(0, round((now - st).total_seconds() / 60))
    upd_res = await (
        supabase_client.table("workout_sessions")
        .update({
            "status": "completed",
            "end_time": now.isoformat(),
        })
        .eq("id", id)
        .eq("user_id", user_id)
        .execute()
    )
    updated_session = upd_res.data[0]
    updated_session["duration_minutes"] = duration_minutes
    updated_session["sets"] = sets
    return FinishOut(
        session=WorkoutSessionOut(**updated_session),
        sets_logged=sets_logged,
        duration_minutes=duration_minutes,
        muscle_groups=muscle_groups,
    )


@router.delete("/{id}")
async def cancel_workout(
    id: str,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    sess_res = await supabase_client.table("workout_sessions").select("*").eq("user_id", user_id).eq("id", id).execute()
    if not sess_res.data:
        raise HTTPException(status_code=404, detail="Workout not found")
    session = sess_res.data[0]
    session_status = session.get("status")
    if session_status == "cancelled":
        return {"status": "cancelled"}
    if session_status == "completed":
        completed_sets_res = await (
            supabase_client.table("workout_sets_logged")
            .select("id, completed")
            .eq("user_id", user_id)
            .eq("session_id", id)
            .eq("completed", True)
            .limit(1)
            .execute()
        )
        if any(s.get("completed") is True for s in (completed_sets_res.data or [])):
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Cannot cancel a completed workout session",
            )

    await (
        supabase_client.table("workout_sessions")
        .update({"status": "cancelled"})
        .eq("id", id)
        .eq("user_id", user_id)
        .execute()
    )
    return {"status": "cancelled"}


@router.get("/calendar")
async def get_workout_calendar(
    month: str,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    try:
        first_date, last_date = month_bounds(month)
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid month format: {str(e)}",
        ) from e

    first_iso = first_date.isoformat()
    last_iso = last_date.isoformat()
    sessions = await fetch_all_rows(
        lambda: (
            supabase_client.table("workout_sessions")
            .select("id, local_date, status")
            .eq("user_id", user_id)
            .eq("status", "completed")
            .gte("local_date", first_iso)
            .lte("local_date", last_iso)
            .order("local_date")
            .order("id")
        )
    )
    active_sessions = await filter_counted_completed_sessions(
        supabase_client, user_id, sessions
    )
    dates = sorted({r["local_date"] for r in active_sessions if r.get("local_date")})
    return {"dates": dates}


@router.get("/history", response_model=list[WorkoutSessionOut])
async def get_workout_history(
    days: int = Query(default=30, ge=1, le=365),
    month: str | None = Query(default=None),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    if month is not None:
        try:
            first_date, last_date = month_bounds(month)
        except ValueError as e:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid month format: {str(e)}",
            ) from e
        first_iso = first_date.isoformat()
        last_iso = last_date.isoformat()
        data = await fetch_all_rows(
            lambda: (
                supabase_client.table("workout_sessions")
                .select("*")
                .eq("user_id", user_id)
                .gte("local_date", first_iso)
                .lte("local_date", last_iso)
                .order("start_time", desc=True)
                .order("id")
            )
        )
    else:
        start_date = await window_start_date(supabase_client, user_id, days)
        data = await fetch_all_rows(
            lambda: (
                supabase_client.table("workout_sessions")
                .select("*")
                .eq("user_id", user_id)
                .gte("local_date", start_date)
                .order("start_time", desc=True)
                .order("id")
            )
        )
    active_completed = await filter_counted_completed_sessions(
        supabase_client, user_id, data
    )
    counted_ids = {str(s["id"]) for s in active_completed}
    data = [
        item
        for item in data
        if item.get("status") != "completed" or str(item["id"]) in counted_ids
    ]
    routine_names = await fetch_routine_names(
        supabase_client, user_id, [item.get("routine_id") for item in data]
    )
    for item in data:
        rid = item.get("routine_id")
        item["routine_name"] = routine_names.get(str(rid)) if rid else None
        item["duration_minutes"] = compute_duration_minutes(
            item["start_time"], item.get("end_time")
        )
        item["sets"] = []
    return data


@router.post("/{id}/feedback", response_model=FeedbackOut)
async def submit_workout_feedback(
    id: str,
    payload: FeedbackIn,
    response: Response,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]

    sess_res = await supabase_client.table("workout_sessions").select("*").eq("user_id", user_id).eq("id", id).execute()
    if not sess_res.data:
        raise HTTPException(status_code=404, detail="Workout not found")
    session = sess_res.data[0]

    if session.get("status") != "completed":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Cannot submit feedback for workout with status '{session.get('status')}'; session must be completed",
        )

    # Check if feedback already submitted for this session
    existing_fb = await (
        supabase_client.table("workout_feedback")
        .select("id")
        .eq("session_id", id)
        .execute()
    )
    if existing_fb.data:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Feedback already exists for this workout session",
        )

    # Derive affected muscle groups from completed sets via catalog
    sets_res = await (
        supabase_client.table("workout_sets_logged")
        .select("session_id, exercise_id, completed")
        .eq("user_id", user_id)
        .eq("session_id", id)
        .eq("completed", True)
        .execute()
    )
    _, counted_by_session = filter_counted_sessions_and_sets(
        [session], sets_res.data or []
    )
    sets = counted_by_session.get(str(session["id"]), [])
    ex_ids = list({s["exercise_id"] for s in sets if s.get("exercise_id")})
    affected_muscles = []
    if ex_ids:
        exs_res = await (
            supabase_client.table("exercises")
            .select("muscle_group")
            .eq("user_id", user_id)
            .in_("id", ex_ids)
            .execute()
        )
        if exs_res.data:
            affected_muscles = sorted(list({e["muscle_group"] for e in exs_res.data if e.get("muscle_group")}))

    rpe_desc = get_rpe_descriptor(payload.rpe)
    session_end = parse_datetime(str(session.get("end_time") or session.get("start_time")))

    feedback_data = {
        "session_id": id,
        "user_id": user_id,
        "rpe": payload.rpe,
        "rpe_descriptor": rpe_desc,
        "private_note": payload.private_note,
        "affected_muscle_groups": affected_muscles,
    }
    fb_res = await supabase_client.table("workout_feedback").insert(feedback_data).execute()
    if not fb_res.data:
        raise HTTPException(status_code=400, detail="Failed to save workout feedback")

    # Update recovery clock for each affected muscle anchored on session_end
    for muscle in affected_muscles:
        eff_hours, full_rec = calculate_recovery(muscle, payload.rpe, session_end)
        base_hours = BASE_RECOVERY_HOURS.get(muscle, 48)

        recovery_entry = {
            "user_id": user_id,
            "muscle_group": muscle,
            "last_session_id": id,
            "last_trained_at": session_end.isoformat(),
            "last_rpe": payload.rpe,
            "full_recovery_at": full_rec.isoformat(),
            "base_recovery_hours": base_hours,
            "effective_recovery_hours": eff_hours,
            "updated_at": datetime.now(timezone.utc).isoformat(),
        }
        await (
            supabase_client.table("muscle_recovery_state")
            .upsert(recovery_entry, on_conflict="user_id,muscle_group")
            .execute()
        )

    response.status_code = status.HTTP_201_CREATED
    saved = fb_res.data[0]
    return FeedbackOut(
        id=saved["id"],
        session_id=saved["session_id"],
        rpe=saved["rpe"],
        rpe_descriptor=saved["rpe_descriptor"],
        affected_muscle_groups=saved.get("affected_muscle_groups") or [],
        created_at=saved.get("created_at"),
    )


@router.get("/recovery", response_model=list[MuscleRecoveryStateOut])
async def get_muscle_recovery(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]

    res = await supabase_client.table("muscle_recovery_state").select("*").eq("user_id", user_id).execute()
    existing_states = {row["muscle_group"]: row for row in res.data} if (res.data is not None) else {}

    now = datetime.now(tz=timezone.utc)
    all_muscles = [m.value for m in MuscleGroup]
    response_list = []

    for muscle in all_muscles:
        if muscle in existing_states:
            state = existing_states[muscle]
            try:
                last_trained_at = parse_datetime(str(state["last_trained_at"]))
                full_recovery_at = parse_datetime(str(state["full_recovery_at"]))
            except ValueError as e:
                logger.error("Database recovery data corrupted for user %s: %s", user_id, str(e))
                raise HTTPException(
                    status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                    detail="Database recovery timestamps are corrupted",
                ) from e

            eff_hours = float(state["effective_recovery_hours"])
            if eff_hours <= 0:
                pct = 100.0
            else:
                elapsed_hours = (now - last_trained_at).total_seconds() / 3600.0
                pct = min(100.0, max(0.0, (elapsed_hours / eff_hours) * 100.0))

            response_list.append(MuscleRecoveryStateOut(
                id=state.get("id"),
                user_id=user_id,
                muscle_group=muscle,
                last_session_id=state.get("last_session_id"),
                last_trained_at=last_trained_at,
                last_rpe=state.get("last_rpe"),
                full_recovery_at=full_recovery_at,
                base_recovery_hours=state["base_recovery_hours"],
                effective_recovery_hours=eff_hours,
                recovery_pct=round(pct, 1),
                created_at=state.get("created_at"),
                updated_at=state.get("updated_at"),
            ))
        else:
            base_hours = BASE_RECOVERY_HOURS.get(muscle, 48)
            response_list.append(MuscleRecoveryStateOut(
                user_id=user_id,
                muscle_group=muscle,
                base_recovery_hours=base_hours,
                effective_recovery_hours=float(base_hours),
                recovery_pct=100.0,
            ))

    return response_list


@router.get("/stats", response_model=WorkoutStatsOut)
async def get_workout_stats(
    weeks: int = Query(default=12, ge=1, le=53),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    tz = await get_user_timezone(supabase_client, user_id)
    return await compute_workout_stats(
        supabase_client,
        user_id,
        today=today_in(tz),
        weeks=weeks,
    )


@router.get("/{id}", response_model=WorkoutDetailOut)
async def get_workout(
    id: str,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    detail = await get_workout_detail(supabase_client, current_user["user_id"], id)
    if detail is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Workout not found")
    return detail
