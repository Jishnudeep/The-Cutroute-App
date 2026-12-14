from datetime import timedelta
from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, Query, Response
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.cardio import (
    CardioSessionCreate,
    CardioSessionResponse,
    StepLogCreate,
    StepLogResponse,
)
from backend.services.dates import get_user_timezone, today_in
from backend.services.idempotency import idempotent_insert_by_id

router = APIRouter(prefix="/api/cardio", tags=["cardio"])


async def _window_start_date(supabase_client: AsyncClient, user_id: str, days: int) -> str:
    tz = await get_user_timezone(supabase_client, user_id)
    return (today_in(tz) - timedelta(days=days - 1)).isoformat()


@router.post("/sessions", response_model=CardioSessionResponse)
async def log_cardio(
    payload: CardioSessionCreate,
    response: Response,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    data = {
        "user_id": user_id,
        "type": payload.activity_type.value,
        "activity_type": payload.activity_type.value,
        "intensity": payload.intensity.value,
        "duration_minutes": payload.duration_minutes,
        "calories_burned": payload.calories_burned,
        "distance_km": payload.distance_km,
        "date": str(payload.date),
    }
    row, status_code = await idempotent_insert_by_id(
        supabase_client,
        "cardio_sessions",
        user_id,
        payload.id,
        data,
        conflict_detail="A cardio session with this id already exists.",
        failure_detail="Failed to log cardio session",
    )
    response.status_code = status_code
    return row


@router.get("/sessions", response_model=list[CardioSessionResponse])
async def get_cardio_sessions(
    days: int = Query(default=7, ge=1, le=90),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    start_date = await _window_start_date(supabase_client, user_id, days)
    res = await (
        supabase_client.table("cardio_sessions")
        .select("*")
        .eq("user_id", user_id)
        .gte("date", start_date)
        .order("date", desc=True)
        .order("created_at", desc=True)
        .execute()
    )
    return res.data or []


@router.delete("/sessions/{id}")
async def delete_cardio_session(
    id: UUID,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    res = await (
        supabase_client.table("cardio_sessions")
        .delete()
        .eq("id", str(id))
        .eq("user_id", user_id)
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=404, detail="Cardio session not found")
    return {"message": "Cardio session deleted"}


@router.post("/steps", response_model=StepLogResponse)
async def log_steps(
    payload: StepLogCreate,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    data = {"user_id": user_id, "step_count": payload.step_count, "date": str(payload.date)}
    res = await supabase_client.table("steps").upsert(data, on_conflict="user_id,date").execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Failed to log steps")
    return res.data[0]


@router.get("/steps", response_model=list[StepLogResponse])
async def get_steps(
    days: int = Query(default=7, ge=1, le=90),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    start_date = await _window_start_date(supabase_client, user_id, days)
    res = await (
        supabase_client.table("steps")
        .select("*")
        .eq("user_id", user_id)
        .gte("date", start_date)
        .order("date", desc=True)
        .execute()
    )
    return res.data or []
