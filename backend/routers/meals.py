from datetime import date as date_type, timezone
from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, Query, Response
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.meals import (
    MealConsumed,
    MealCreate,
    MealResponse,
    MealSummaryResponse,
    MealTargets,
    MealUpdate,
)
from backend.services.dates import get_user_timezone, today_in, utc_now
from backend.services.exercise_names import name_key
from backend.services.idempotency import idempotent_insert_by_id

router = APIRouter(prefix="/api/meals", tags=["meals"])

_TARGET_FIELDS = (
    "daily_calorie_target",
    "daily_protein_target_g",
    "daily_carbs_target_g",
    "daily_fat_target_g",
)


@router.post("", response_model=MealResponse)
async def log_meal(
    payload: MealCreate,
    response: Response,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    logged_at = (payload.logged_at.astimezone(timezone.utc) if payload.logged_at else utc_now()).isoformat()
    data = {
        "user_id": user_id,
        "name": payload.name,
        "calories": payload.calories,
        "protein_g": payload.protein_g,
        "carbs_g": payload.carbs_g,
        "fat_g": payload.fat_g,
        "fiber_g": payload.fiber_g,
        "meal_type": payload.meal_type.value,
        "date": str(payload.date),
        "source": payload.source.value,
        "logged_at": logged_at,
    }
    row, status_code = await idempotent_insert_by_id(
        supabase_client,
        "meals",
        user_id,
        payload.id,
        data,
        conflict_detail="A meal with this id already exists.",
        failure_detail="Failed to log meal",
    )
    response.status_code = status_code
    return row


@router.get("", response_model=list[MealResponse])
async def get_meals(
    date: date_type | None = Query(default=None),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    if date is None:
        tz = await get_user_timezone(supabase_client, user_id)
        date = today_in(tz)
    res = await (
        supabase_client.table("meals")
        .select("*")
        .eq("user_id", user_id)
        .eq("date", str(date))
        .order("logged_at")
        .order("created_at")
        .execute()
    )
    return res.data or []


@router.get("/recent", response_model=list[MealResponse])
async def get_recent_meals(
    limit: int = Query(default=8, ge=1, le=20),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    res = await (
        supabase_client.table("meals")
        .select("*")
        .eq("user_id", user_id)
        .order("logged_at", desc=True)
        .order("created_at", desc=True)
        .limit(200)
        .execute()
    )
    seen_keys: set[str] = set()
    recent: list[dict] = []
    for row in res.data or []:
        key = name_key(row.get("name") or "")
        if key not in seen_keys:
            seen_keys.add(key)
            recent.append(row)
            if len(recent) == limit:
                break
    return recent


@router.get("/summary", response_model=MealSummaryResponse)
async def get_daily_summary(
    date: date_type | None = Query(default=None),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    if date is None:
        tz = await get_user_timezone(supabase_client, user_id)
        date = today_in(tz)

    profile_res = await (
        supabase_client.table("profiles")
        .select(", ".join(_TARGET_FIELDS))
        .eq("id", user_id)
        .execute()
    )
    targets: MealTargets | None = None
    if profile_res.data:
        profile_row = profile_res.data[0]
        if any(profile_row.get(k) is not None for k in _TARGET_FIELDS):
            targets = MealTargets(**{k: profile_row.get(k) for k in _TARGET_FIELDS})

    meals_res = await (
        supabase_client.table("meals")
        .select("*")
        .eq("user_id", user_id)
        .eq("date", str(date))
        .execute()
    )
    meals = meals_res.data or []
    consumed = MealConsumed(
        calories=int(sum(m.get("calories") or 0 for m in meals)),
        protein_g=round(sum(float(m.get("protein_g") or 0.0) for m in meals), 1),
        carbs_g=round(sum(float(m.get("carbs_g") or 0.0) for m in meals), 1),
        fat_g=round(sum(float(m.get("fat_g") or 0.0) for m in meals), 1),
        fiber_g=round(sum(float(m.get("fiber_g") or 0.0) for m in meals), 1),
    )
    return MealSummaryResponse(date=date, targets=targets, consumed=consumed)


@router.put("/{id}", response_model=MealResponse)
async def update_meal(
    id: UUID,
    payload: MealUpdate,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    data = payload.model_dump(exclude_unset=True)
    if "date" in data:
        data["date"] = str(data["date"])
    if "meal_type" in data and payload.meal_type is not None:
        data["meal_type"] = payload.meal_type.value
    res = await (
        supabase_client.table("meals")
        .update(data)
        .eq("id", str(id))
        .eq("user_id", user_id)
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=404, detail="Meal not found")
    return res.data[0]


@router.delete("/{id}")
async def delete_meal(
    id: UUID,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    res = await (
        supabase_client.table("meals")
        .delete()
        .eq("id", str(id))
        .eq("user_id", user_id)
        .execute()
    )
    if not res.data:
        raise HTTPException(status_code=404, detail="Meal not found")
    return {"message": "Meal successfully deleted"}
