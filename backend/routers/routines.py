from fastapi import APIRouter, Depends, HTTPException
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.routines import RoutineCreate, RoutineResponse, ExerciseCreate, ExerciseResponse

router = APIRouter(prefix="/api/routines", tags=["routines"])

@router.post("", response_model=RoutineResponse)
async def create_routine(
    payload: RoutineCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = payload.model_dump()
    data["user_id"] = user_id
    res = await supabase_client.table("routines").insert(data).execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Failed to create routine")
    return res.data[0]

@router.get("", response_model=list[RoutineResponse])
async def get_routines(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    res = await supabase_client.table("routines").select("*, exercises(*)").eq("user_id", user_id).eq("is_archived", False).execute()
    return res.data

@router.get("/{id}", response_model=RoutineResponse)
async def get_routine(
    id: str, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    res = await supabase_client.table("routines").select("*, exercises(*)").eq("id", id).eq("user_id", user_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Routine not found")
    return res.data[0]

@router.put("/{id}", response_model=RoutineResponse)
async def update_routine(
    id: str, 
    payload: RoutineCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = payload.model_dump(exclude_unset=True)
    res = await supabase_client.table("routines").update(data).eq("id", id).eq("user_id", user_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Routine not found")
    return res.data[0]

@router.delete("/{id}")
async def delete_routine(
    id: str, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    res = await supabase_client.table("routines").update({"is_archived": True}).eq("id", id).eq("user_id", user_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Routine not found")
    return {"message": "Routine successfully archived"}

@router.post("/{id}/exercises", response_model=ExerciseResponse)
async def add_exercise(
    id: str, 
    payload: ExerciseCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = payload.model_dump()
    data["user_id"] = user_id
    data["routine_id"] = id
    res = await supabase_client.table("exercises").insert(data).execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Failed to add exercise")
    return res.data[0]

@router.put("/{rid}/exercises/{eid}", response_model=ExerciseResponse)
async def update_exercise(
    rid: str, 
    eid: str, 
    payload: ExerciseCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = payload.model_dump(exclude_unset=True)
    res = await supabase_client.table("exercises").update(data).eq("id", eid).eq("routine_id", rid).eq("user_id", user_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Exercise not found")
    return res.data[0]

@router.delete("/{rid}/exercises/{eid}")
async def delete_exercise(
    rid: str, 
    eid: str, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    res = await supabase_client.table("exercises").delete().eq("id", eid).eq("routine_id", rid).eq("user_id", user_id).execute()
    if not res.data:
         raise HTTPException(status_code=404, detail="Exercise not found")
    return {"message": "Exercise deleted"}
