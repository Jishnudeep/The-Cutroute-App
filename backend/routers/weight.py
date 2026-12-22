from fastapi import APIRouter, Depends, HTTPException, Query
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.weight import WeightLogCreate, WeightLogResponse, WeightTrendOut
from backend.services.dates import today_in, validate_timezone, window_start_date
from backend.services.query import fetch_all_rows
from backend.services.weight_trend import compute_weight_trend

router = APIRouter(prefix="/api/weight", tags=["weight"])


@router.get("/trend", response_model=WeightTrendOut)
async def get_weight_trend(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    prof_res = await (
        supabase_client.table("profiles")
        .select("timezone, goal, target_weight_kg, weekly_rate_kg, maintenance_calories, daily_calorie_target")
        .eq("id", user_id)
        .execute()
    )
    profile = prof_res.data[0] if prof_res.data else {}
    tz = "UTC"
    if profile.get("timezone"):
        try:
            tz = validate_timezone(profile["timezone"])
        except ValueError:
            tz = "UTC"

    rows = await fetch_all_rows(
        lambda: (
            supabase_client.table("body_weight_log")
            .select("date, weight_kg")
            .eq("user_id", user_id)
            .order("date")
            .order("id")
        )
    )
    return compute_weight_trend(
        rows,
        today=today_in(tz),
        goal=profile.get("goal"),
        target_weight_kg=(
            float(profile["target_weight_kg"])
            if profile.get("target_weight_kg") is not None
            else None
        ),
        maintenance_calories=profile.get("maintenance_calories"),
        daily_calorie_target=profile.get("daily_calorie_target"),
    )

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
