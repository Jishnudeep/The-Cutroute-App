from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.exercises import ExerciseCreate, ExerciseOut, ExerciseUpdate, LiftExerciseOut
from backend.schemas.workouts import PreviousOut, PreviousSetOut
from backend.services.dates import get_user_timezone, today_in
from backend.services.dropsets import drop_index_of, main_sets_only
from backend.services.exercise_names import name_key
from backend.services.query import MAX_QUERY_ROWS
from backend.services.workout_service import build_lifts_list, parse_datetime, sort_sets_logged
from backend.services.workout_stats import (
    HistoryPoint,
    HistorySetOut,
    estimate_1rm,
    mark_prs,
    session_volume,
    top_weight_and_reps,
)

router = APIRouter(prefix="/api/exercises", tags=["exercises"])


@router.get("", response_model=list[ExerciseOut])
async def get_exercises(
    q: str | None = Query(None),
    include_archived: bool = Query(False),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    query = supabase_client.table("exercises").select("*").eq("user_id", user_id)
    if not include_archived:
        query = query.eq("is_archived", False)

    res = await query.order("name").execute()
    data = res.data or []
    if q:
        q_lower = q.lower()
        data = [item for item in data if q_lower in item.get("name", "").lower()]

    return data


@router.post("", response_model=ExerciseOut)
async def create_exercise(
    payload: ExerciseCreate,
    response: Response,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    nkey = name_key(payload.name)

    # Check for existing matching (user_id, name_key)
    existing_res = await (
        supabase_client.table("exercises")
        .select("*")
        .eq("user_id", user_id)
        .eq("name_key", nkey)
        .execute()
    )
    if existing_res.data:
        response.status_code = status.HTTP_200_OK
        return existing_res.data[0]

    # Create new exercise
    row = {
        "user_id": user_id,
        "name": payload.name,
        "name_key": nkey,
        "muscle_group": payload.muscle_group.value if hasattr(payload.muscle_group, "value") else str(payload.muscle_group),
        "equipment": payload.equipment,
        "is_archived": False,
    }
    insert_res = await supabase_client.table("exercises").insert(row).execute()
    if not insert_res.data:
        raise HTTPException(status_code=400, detail="Failed to create exercise")

    response.status_code = status.HTTP_201_CREATED
    return insert_res.data[0]


@router.get("/lifts", response_model=list[LiftExerciseOut])
async def get_exercises_lifts(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    tz = await get_user_timezone(supabase_client, user_id)
    return await build_lifts_list(supabase_client, user_id, today=today_in(tz))


@router.get("/{exercise_id}/previous", response_model=PreviousOut | None)
async def get_exercise_previous(
    exercise_id: str,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    ex_res = await supabase_client.table("exercises").select("*").eq("user_id", user_id).eq("id", exercise_id).execute()
    if not ex_res.data:
        raise HTTPException(status_code=404, detail="Exercise not found")

    sets_res = await (
        supabase_client.table("workout_sets_logged")
        .select("*")
        .eq("user_id", user_id)
        .eq("exercise_id", exercise_id)
        .order("logged_at", desc=True)
        .execute()
    )
    if not sets_res.data:
        return None

    session_ids = list({s["session_id"] for s in sets_res.data if s.get("session_id")})
    if not session_ids:
        return None

    sess_res = await (
        supabase_client.table("workout_sessions")
        .select("*")
        .eq("user_id", user_id)
        .eq("status", "completed")
        .in_("id", session_ids)
        .order("start_time", desc=True)
        .limit(1)
        .execute()
    )
    if not sess_res.data:
        return None

    newest_sess = sess_res.data[0]
    matched_sets = sorted(
        (s for s in sets_res.data if s.get("session_id") == newest_sess["id"]),
        key=lambda s: (int(s.get("set_number") or 0), drop_index_of(s)),
    )

    return PreviousOut(
        local_date=str(newest_sess["local_date"]),
        sets=[
            PreviousSetOut(
                set_number=s.get("set_number", 0),
                drop_index=drop_index_of(s),
                reps=s.get("reps") or 0,
                weight_kg=float(s.get("weight_kg") or 0.0),
            )
            for s in matched_sets
        ],
    )


@router.get("/{exercise_id}/history", response_model=list[HistoryPoint])
async def get_exercise_history(
    exercise_id: str,
    limit: int = Query(20, ge=1, le=500),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    ex_res = await supabase_client.table("exercises").select("*").eq("user_id", user_id).eq("id", exercise_id).execute()
    if not ex_res.data:
        raise HTTPException(status_code=404, detail="Exercise not found")

    sets_res = await (
        supabase_client.table("workout_sets_logged")
        .select("*")
        .eq("user_id", user_id)
        .eq("exercise_id", exercise_id)
        .order("logged_at", desc=True)
        .execute()
    )
    rows = sets_res.data or []
    if not rows:
        return []
    cap_hit = len(rows) >= MAX_QUERY_ROWS

    sets_by_sess: dict[str, list[dict]] = {}
    for s in rows:
        sid = s.get("session_id")
        if sid:
            sets_by_sess.setdefault(sid, []).append(s)

    session_ids = list(sets_by_sess.keys())
    sess_res = await (
        supabase_client.table("workout_sessions")
        .select("*")
        .eq("user_id", user_id)
        .eq("status", "completed")
        .in_("id", session_ids)
        .order("start_time")
        .execute()
    )
    if not sess_res.data:
        return []

    sessions = sorted(
        sess_res.data,
        key=lambda sess: parse_datetime(str(sess["start_time"])).timestamp(),
    )
    if cap_hit and sessions:
        sessions = sessions[1:]

    points: list[HistoryPoint] = []
    for sess in sessions:
        sid = sess["id"]
        sess_sets = sort_sets_logged(sets_by_sess.get(sid, []))
        main_sets = main_sets_only(sess_sets)
        if not main_sets:
            continue
        top_weight, top_reps = top_weight_and_reps(main_sets)
        est_1rm = max((estimate_1rm(float(s.get("weight_kg") or 0.0), int(s.get("reps") or 0)) for s in main_sets), default=0.0)
        vol = session_volume(sess_sets)
        points.append(HistoryPoint(
            session_id=str(sid),
            local_date=str(sess["local_date"]),
            top_weight_kg=top_weight,
            top_reps=top_reps,
            est_1rm_kg=est_1rm,
            volume_kg=vol,
            is_pr=False,
            sets=[
                HistorySetOut(
                    set_number=s.get("set_number", 0),
                    drop_index=drop_index_of(s),
                    reps=int(s.get("reps") or 0),
                    weight_kg=float(s.get("weight_kg") or 0.0),
                )
                for s in sess_sets
            ],
        ))

    points_with_prs = mark_prs(points)
    if len(points_with_prs) > limit:
        points_with_prs = points_with_prs[-limit:]
    return points_with_prs


@router.delete("/{id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_exercise(
    id: str,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]

    ex_res = await (
        supabase_client.table("exercises")
        .select("id")
        .eq("id", id)
        .eq("user_id", user_id)
        .execute()
    )
    if not ex_res.data:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Exercise not found")

    # Check if exercise is used in any routines
    usage_res = await (
        supabase_client.table("routine_exercises")
        .select("*")
        .eq("user_id", user_id)
        .eq("exercise_id", id)
        .execute()
    )
    if usage_res.data:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Cannot delete catalog exercise that is used in routines",
        )

    await (
        supabase_client.table("exercises")
        .delete()
        .eq("id", id)
        .eq("user_id", user_id)
        .execute()
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)
