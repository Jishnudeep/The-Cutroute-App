from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.exercises import ExerciseCreate, ExerciseOut, ExerciseUpdate
from backend.services.exercise_names import name_key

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


@router.delete("/{id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_exercise(
    id: str,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]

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
