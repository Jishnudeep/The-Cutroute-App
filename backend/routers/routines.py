from fastapi import APIRouter, Depends, HTTPException, Response, status
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.routines import (
    RoutineCreate,
    RoutineExerciseOut,
    RoutineOut,
    RoutineUpdate,
)
from backend.services.routine_service import validate_superset_groups

router = APIRouter(prefix="/api/routines", tags=["routines"])


def _format_routine(routine_dict: dict, r_exercises: list[dict], ex_map: dict[str, dict]) -> RoutineOut:
    exercises_out = []
    sorted_r_ex = sorted(r_exercises, key=lambda x: x.get("sort_order", 0))
    for re in sorted_r_ex:
        ex_id = str(re["exercise_id"])
        cat = ex_map.get(ex_id, {})
        exercises_out.append(
            RoutineExerciseOut(
                id=str(re["id"]),
                exercise_id=ex_id,
                name=cat.get("name", "Unknown"),
                muscle_group=cat.get("muscle_group", ""),
                sort_order=re["sort_order"],
                target_sets=re["target_sets"],
                target_reps_min=re.get("target_reps_min"),
                target_reps_max=re.get("target_reps_max"),
                start_weight_kg=re.get("start_weight_kg"),
                superset_group=re.get("superset_group"),
            )
        )
    return RoutineOut(
        id=str(routine_dict["id"]),
        name=routine_dict["name"],
        notes=routine_dict.get("notes"),
        is_archived=routine_dict.get("is_archived", False),
        exercises=exercises_out,
    )


@router.post("", response_model=RoutineOut, status_code=status.HTTP_201_CREATED)
async def create_routine(
    payload: RoutineCreate,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    validate_superset_groups(payload.exercises)
    routine_row = {
        "user_id": user_id,
        "name": payload.name,
        "notes": payload.notes,
        "is_archived": False,
    }
    r_res = await supabase_client.table("routines").insert(routine_row).execute()
    if not r_res.data:
        raise HTTPException(status_code=400, detail="Failed to create routine")

    created_routine = r_res.data[0]
    routine_id = created_routine["id"]

    r_exercises = []
    if payload.exercises:
        rows = [
            {
                "user_id": user_id,
                "routine_id": routine_id,
                "exercise_id": e.exercise_id,
                "sort_order": e.sort_order,
                "target_sets": e.target_sets,
                "target_reps_min": e.target_reps_min,
                "target_reps_max": e.target_reps_max,
                "start_weight_kg": e.start_weight_kg,
                "superset_group": e.superset_group,
            }
            for e in payload.exercises
        ]
        re_res = await supabase_client.table("routine_exercises").insert(rows).execute()
        r_exercises = re_res.data or []

    # Fetch catalog exercises to attach name and muscle_group
    ex_res = await supabase_client.table("exercises").select("*").eq("user_id", user_id).execute()
    ex_map = {str(e["id"]): e for e in ex_res.data or []}

    return _format_routine(created_routine, r_exercises, ex_map)


@router.get("", response_model=list[RoutineOut])
async def get_routines(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    r_res = (
        await supabase_client.table("routines")
        .select("*")
        .eq("user_id", user_id)
        .eq("is_archived", False)
        .order("created_at")
        .execute()
    )
    routines = r_res.data or []

    # Fetch all routine exercises for this user
    re_res = await supabase_client.table("routine_exercises").select("*").eq("user_id", user_id).execute()
    all_re = re_res.data or []

    # Fetch catalog exercises
    ex_res = await supabase_client.table("exercises").select("*").eq("user_id", user_id).execute()
    ex_map = {str(e["id"]): e for e in ex_res.data or []}

    re_by_routine: dict[str, list[dict]] = {}
    for re in all_re:
        re_by_routine.setdefault(str(re["routine_id"]), []).append(re)

    return [_format_routine(r, re_by_routine.get(str(r["id"]), []), ex_map) for r in routines]


@router.get("/{id}", response_model=RoutineOut)
async def get_routine(
    id: str,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    r_res = await supabase_client.table("routines").select("*").eq("id", id).eq("user_id", user_id).execute()
    if not r_res.data:
        raise HTTPException(status_code=404, detail="Routine not found")

    routine = r_res.data[0]
    re_res = await supabase_client.table("routine_exercises").select("*").eq("routine_id", id).eq("user_id", user_id).execute()
    r_exercises = re_res.data or []

    ex_res = await supabase_client.table("exercises").select("*").eq("user_id", user_id).execute()
    ex_map = {str(e["id"]): e for e in ex_res.data or []}

    return _format_routine(routine, r_exercises, ex_map)


@router.put("/{id}", response_model=RoutineOut)
async def update_routine(
    id: str,
    payload: RoutineUpdate,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    r_res = await supabase_client.table("routines").select("*").eq("id", id).eq("user_id", user_id).execute()
    if not r_res.data:
        raise HTTPException(status_code=404, detail="Routine not found")

    if payload.exercises is not None:
        validate_superset_groups(payload.exercises)

    routine_update_data = payload.model_dump(exclude_unset=True, exclude={"exercises"})
    if routine_update_data:
        up_res = await supabase_client.table("routines").update(routine_update_data).eq("id", id).eq("user_id", user_id).execute()
        current_routine = up_res.data[0]
    else:
        current_routine = r_res.data[0]

    # Replaces exercise list only when exercises is present
    if payload.exercises is not None:
        await supabase_client.table("routine_exercises").delete().eq("routine_id", id).eq("user_id", user_id).execute()
        if payload.exercises:
            rows = [
                {
                    "user_id": user_id,
                    "routine_id": id,
                    "exercise_id": e.exercise_id,
                    "sort_order": e.sort_order,
                    "target_sets": e.target_sets,
                    "target_reps_min": e.target_reps_min,
                    "target_reps_max": e.target_reps_max,
                    "start_weight_kg": e.start_weight_kg,
                    "superset_group": e.superset_group,
                }
                for e in payload.exercises
            ]
            re_res = await supabase_client.table("routine_exercises").insert(rows).execute()
            r_exercises = re_res.data or []
        else:
            r_exercises = []
    else:
        re_res = await supabase_client.table("routine_exercises").select("*").eq("routine_id", id).eq("user_id", user_id).execute()
        r_exercises = re_res.data or []

    ex_res = await supabase_client.table("exercises").select("*").eq("user_id", user_id).execute()
    ex_map = {str(e["id"]): e for e in ex_res.data or []}

    return _format_routine(current_routine, r_exercises, ex_map)


@router.delete("/{id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_routine(
    id: str,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    r_res = await (
        supabase_client.table("routines")
        .select("id")
        .eq("id", id)
        .eq("user_id", user_id)
        .execute()
    )
    if not r_res.data:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Routine not found")

    await supabase_client.table("routine_exercises").delete().eq("routine_id", id).eq("user_id", user_id).execute()
    await supabase_client.table("routines").delete().eq("id", id).eq("user_id", user_id).execute()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
