import asyncio
from datetime import date as date_type, timezone
import json
import logging
import time
from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response
from supabase import AsyncClient
from backend.config import settings
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.meals import (
    MealCreate,
    MealDailyOut,
    MealEstimateResponse,
    MealResponse,
    MealSummaryResponse,
    MealTargets,
    MealUpdate,
)
from backend.services.ai import (
    AIProvider,
    MealSearchEstimator,
    get_ai_provider,
    get_backup_ai_provider,
    get_meal_search_estimator,
)
from backend.services.ai.meal_estimate import (
    MAX_ESTIMATE_REQUEST_BYTES,
    InvalidEstimateInput,
    NoFoodFoundError,
    validate_estimate_request,
)
from backend.services.ai.meal_search_estimate import estimate_meal_with_fallback
from backend.services.ai.provider import AIUnavailable
from backend.services.ai.rate_limit import EstimateRateLimiter, RateLimitExceeded
from backend.services.dates import get_user_timezone, today_in, utc_now, window_start_date
from backend.services.exercise_names import name_key
from backend.services.idempotency import idempotent_insert_by_id
from backend.services.meal_stats import aggregate_meals_daily, summarize_meals_day
from backend.services.query import fetch_all_rows

logger = logging.getLogger("cutroute.meals")

router = APIRouter(prefix="/api/meals", tags=["meals"])

_rate_limiter = EstimateRateLimiter(
    per_minute=settings.ESTIMATE_PER_MINUTE,
    daily_cap=settings.ESTIMATE_DAILY_CAP,
)


def get_estimate_rate_limiter() -> EstimateRateLimiter:
    return _rate_limiter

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


@router.get("/daily", response_model=list[MealDailyOut])
async def get_meals_daily(
    days: int = Query(default=30, ge=1, le=400),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    start_date = await window_start_date(supabase_client, user_id, days)
    meals = await fetch_all_rows(
        lambda: (
            supabase_client.table("meals")
            .select("id, date, calories, protein_g, carbs_g, fat_g, fiber_g")
            .eq("user_id", user_id)
            .gte("date", start_date)
            .order("date")
            .order("id")
        )
    )
    return aggregate_meals_daily(meals)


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
        .select("*")
        .eq("id", user_id)
        .execute()
    )
    targets: MealTargets | None = None
    cardio_adds_to_budget = False
    if profile_res.data:
        profile_row = profile_res.data[0]
        if any(profile_row.get(k) is not None for k in _TARGET_FIELDS):
            targets = MealTargets(**{k: profile_row.get(k) for k in _TARGET_FIELDS})
        cardio_adds_to_budget = bool(profile_row.get("cardio_adds_to_budget"))

    meals_res = await (
        supabase_client.table("meals")
        .select("*")
        .eq("user_id", user_id)
        .eq("date", str(date))
        .execute()
    )
    cardio_res = await (
        supabase_client.table("cardio_sessions")
        .select("id, calories_burned")
        .eq("user_id", user_id)
        .eq("date", str(date))
        .execute()
    )
    cardio_kcal = sum(
        int(row["calories_burned"])
        for row in (cardio_res.data or [])
        if row.get("calories_burned") is not None
    )
    consumed = summarize_meals_day(meals_res.data or [])
    return MealSummaryResponse(
        date=date,
        targets=targets,
        consumed=consumed,
        cardio_adds_to_budget=cardio_adds_to_budget,
        cardio_kcal=cardio_kcal,
    )


@router.post("/estimate", response_model=MealEstimateResponse)
async def estimate_meal_endpoint(
    request: Request,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
    ai_provider: AIProvider = Depends(get_ai_provider),
    backup_provider: AIProvider | None = Depends(get_backup_ai_provider),
    search_estimator: MealSearchEstimator | None = Depends(get_meal_search_estimator),
    rate_limiter: EstimateRateLimiter = Depends(get_estimate_rate_limiter),
):
    started = time.monotonic()
    raw_content_length = request.headers.get("content-length")
    if raw_content_length is not None:
        try:
            content_length = int(raw_content_length)
        except ValueError:
            content_length = None
        if content_length is not None and content_length > MAX_ESTIMATE_REQUEST_BYTES:
            logger.info(
                "Meal estimate rejected outcome=payload_too_large status=413 elapsed_ms=%d",
                round((time.monotonic() - started) * 1000),
            )
            raise HTTPException(
                status_code=413,
                detail="That photo is too large. Try another one.",
            )

    chunks: list[bytes] = []
    total_bytes = 0
    async for chunk in request.stream():
        total_bytes += len(chunk)
        if total_bytes > MAX_ESTIMATE_REQUEST_BYTES:
            logger.info(
                "Meal estimate rejected outcome=payload_too_large status=413 elapsed_ms=%d",
                round((time.monotonic() - started) * 1000),
            )
            raise HTTPException(
                status_code=413,
                detail="That photo is too large. Try another one.",
            )
        chunks.append(chunk)

    try:
        body = json.loads(b"".join(chunks))
    except (ValueError, UnicodeDecodeError):
        logger.info("Meal estimate rejected outcome=invalid_json status=422 elapsed_ms=%d", round((time.monotonic() - started) * 1000))
        raise HTTPException(status_code=422, detail="Send a meal description or a photo.") from None

    try:
        text, image = await asyncio.to_thread(validate_estimate_request, body)
    except InvalidEstimateInput as exc:
        logger.info("Meal estimate rejected outcome=invalid_input status=422 elapsed_ms=%d", round((time.monotonic() - started) * 1000))
        raise HTTPException(status_code=422, detail=str(exc)) from None

    if not ai_provider.is_configured:
        logger.warning("Meal estimate unavailable outcome=missing_key status=503 model=%s elapsed_ms=%d", settings.GEMINI_MODEL, round((time.monotonic() - started) * 1000))
        raise HTTPException(
            status_code=503,
            detail="Estimates aren't available right now. You can still type the numbers in.",
        )

    user_id = current_user["user_id"]
    tz = await get_user_timezone(supabase_client, user_id)
    try:
        rate_limiter.check_and_reserve(user_id, tz)
    except RateLimitExceeded as exc:
        logger.info("Meal estimate rate-limited outcome=rate_limited status=429 elapsed_ms=%d", round((time.monotonic() - started) * 1000))
        raise HTTPException(status_code=429, detail=exc.detail) from None

    try:
        result, path = await estimate_meal_with_fallback(
            search_estimator=search_estimator,
            provider=ai_provider,
            backup_provider=backup_provider,
            text=text,
            image=image,
        )
    except NoFoodFoundError as exc:
        logger.info(
            "Meal estimate no food outcome=no_food status=422 path=%s sources=0 model=%s elapsed_ms=%d",
            exc.path,
            settings.GEMINI_MODEL,
            round((time.monotonic() - started) * 1000),
        )
        raise HTTPException(status_code=422, detail=str(exc)) from None
    except AIUnavailable:
        logger.warning(
            "Meal estimate unavailable outcome=provider_unavailable status=503 path=fallback sources=0 model=%s elapsed_ms=%d",
            settings.GEMINI_MODEL,
            round((time.monotonic() - started) * 1000),
        )
        raise HTTPException(
            status_code=503,
            detail="Estimates aren't available right now. You can still type the numbers in.",
        ) from None

    logger.info(
        "Meal estimate succeeded outcome=ok status=200 path=%s sources=%d model=%s elapsed_ms=%d",
        path,
        len(result.sources),
        settings.GEMINI_MODEL,
        round((time.monotonic() - started) * 1000),
    )
    return result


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
