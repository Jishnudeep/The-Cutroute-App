from fastapi import APIRouter, Depends, HTTPException, Query
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.weight import WeightLogCreate, WeightLogResponse
from backend.services.dates import window_start_date

router = APIRouter(prefix="/api/weight", tags=["weight"])

@router.post("", response_model=WeightLogResponse)
async def log_weight(
    payload: WeightLogCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = {"user_id": user_id, "weight_kg": payload.weight_kg, "date": str(payload.date)}
    res = await supabase_client.table("body_weight_log").upsert(data, on_conflict="user_id,date").execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Failed to log weight")
    return res.data[0]

@router.get("", response_model=list[WeightLogResponse])
async def get_weight_history(
    days: int = Query(default=30, ge=1, le=365),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    start_date = await window_start_date(supabase_client, user_id, days)
    res = await (
        supabase_client.table("body_weight_log")
        .select("*")
        .eq("user_id", user_id)
        .gte("date", start_date)
        .order("date", desc=True)
        .execute()
    )
    return res.data

@router.get("/latest", response_model=WeightLogResponse)
async def get_latest_weight(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    res = await supabase_client.table("body_weight_log").select("*").eq("user_id", user_id).order("date", desc=True).limit(1).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="No weight log found")
    return res.data[0]
