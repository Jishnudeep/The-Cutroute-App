from fastapi import APIRouter, Depends, HTTPException
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.cardio import CardioSessionCreate, CardioSessionResponse, StepLogCreate, StepLogResponse
from datetime import datetime, timedelta, timezone

router = APIRouter(prefix="/api/cardio", tags=["cardio"])

@router.post("/sessions", response_model=CardioSessionResponse)
async def log_cardio(
    payload: CardioSessionCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = payload.model_dump()
    data["user_id"] = user_id
    data["date"] = str(data["date"])
    res = await supabase_client.table("cardio_sessions").insert(data).execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Failed to log cardio session")
    return res.data[0]

@router.get("/sessions", response_model=list[CardioSessionResponse])
async def get_cardio_sessions(
    days: int = 7, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    # H6: Naive datetime.now() to timezone-aware UTC
    start_date = (datetime.now(tz=timezone.utc) - timedelta(days=days)).date()
    res = await supabase_client.table("cardio_sessions").select("*").eq("user_id", user_id).gte("date", str(start_date)).order("date", desc=True).execute()
    return res.data

@router.delete("/sessions/{id}")
async def delete_cardio_session(
    id: str, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    await supabase_client.table("cardio_sessions").delete().eq("id", id).eq("user_id", user_id).execute()
    return {"message": "Cardio session deleted"}

@router.post("/steps", response_model=StepLogResponse)
async def log_steps(
    payload: StepLogCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = {"user_id": user_id, "step_count": payload.step_count, "date": str(payload.date)}
    # steps table has UNIQUE(user_id, date) so we upsert it
    res = await supabase_client.table("steps").upsert(data, on_conflict="user_id,date").execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Failed to log steps")
    return res.data[0]

@router.get("/steps", response_model=list[StepLogResponse])
async def get_steps(
    days: int = 7, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    # H6: Naive datetime.now() to timezone-aware UTC
    start_date = (datetime.now(tz=timezone.utc) - timedelta(days=days)).date()
    res = await supabase_client.table("steps").select("*").eq("user_id", user_id).gte("date", str(start_date)).order("date", desc=True).execute()
    return res.data
