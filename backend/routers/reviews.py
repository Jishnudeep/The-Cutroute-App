from datetime import timedelta
import logging
import time
import uuid

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from supabase import AsyncClient

from backend.config import settings
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.reviews import ReviewCreate, ReviewOut, ReviewQuotaOut
from backend.services.ai import AIProvider, AIUnavailable, get_ai_provider
from backend.services.ai.rate_limit import EstimateRateLimiter, RateLimitExceeded
from backend.services.ai.review import generate_review
from backend.services.ai.review_snapshot import InsufficientDataError, build_review_snapshot
from backend.services.dates import get_user_timezone, today_in, utc_now, window_start_date

logger = logging.getLogger("cutroute.reviews")

router = APIRouter(prefix="/api/reviews", tags=["reviews"])

_REVIEW_ID_NAMESPACE = uuid.UUID("a4f6d9e2-7c3b-4a8e-9f1d-2b5c8e4a1f09")
_UNAVAILABLE_MESSAGE = "Reviews aren't available right now. Please try again later."

_review_rate_limiter = EstimateRateLimiter(
    daily_cap=settings.REVIEW_DAILY_CAP,
    per_minute=None,
    daily_message="You've used today's {daily_cap} reviews. You can ask for more tomorrow.",
)


def get_review_rate_limiter() -> EstimateRateLimiter:
    return _review_rate_limiter


def _review_row_id(user_id: str, review_type: str, date_str: str) -> str:
    return str(uuid.uuid5(_REVIEW_ID_NAMESPACE, f"{user_id}|{review_type}|{date_str}"))


@router.get("/quota", response_model=ReviewQuotaOut)
async def get_review_quota(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
    rate_limiter: EstimateRateLimiter = Depends(get_review_rate_limiter),
):
    user_id = current_user["user_id"]
    tz = await get_user_timezone(supabase_client, user_id)
    return ReviewQuotaOut(
        daily_limit=rate_limiter.daily_cap,
        remaining=rate_limiter.remaining(user_id, tz),
    )


@router.get("", response_model=list[ReviewOut])
async def get_reviews(
    days: int = Query(default=7, ge=1, le=30),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    start_date = await window_start_date(supabase_client, user_id, days)
    res = await (
        supabase_client.table("ai_reviews")
        .select("id, review_type, date, review_text, created_at, updated_at")
        .eq("user_id", user_id)
        .gte("date", start_date)
        .order("date", desc=True)
        .order("updated_at", desc=True)
        .execute()
    )
    return res.data or []


@router.post("", response_model=ReviewOut)
async def create_review(
    payload: ReviewCreate,
    response: Response,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
    ai_provider: AIProvider = Depends(get_ai_provider),
    rate_limiter: EstimateRateLimiter = Depends(get_review_rate_limiter),
):
    user_id = current_user["user_id"]
    tz = await get_user_timezone(supabase_client, user_id)
    local_today = today_in(tz)

    if not (local_today - timedelta(days=7) <= payload.date <= local_today + timedelta(days=1)):
        logger.info(
            "AI review rejected type=%s outcome=invalid_date dropped=0 model_ms=0",
            payload.review_type.value,
        )
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="You can review the last 7 days only.",
        )

    date_str = payload.date.isoformat()
    row_id = _review_row_id(user_id, payload.review_type.value, date_str)

    existing_res = await (
        supabase_client.table("ai_reviews")
        .select("id, review_type, date, review_text, created_at, updated_at")
        .eq("user_id", user_id)
        .eq("review_type", payload.review_type.value)
        .eq("date", date_str)
        .order("updated_at", desc=True)
        .limit(1)
        .execute()
    )
    existing_row = existing_res.data[0] if existing_res.data else None

    if existing_row is not None and not payload.redo:
        logger.info(
            "AI review served type=%s outcome=cached dropped=0 model_ms=0",
            payload.review_type.value,
        )
        response.status_code = status.HTTP_200_OK
        return existing_row

    try:
        snapshot = await build_review_snapshot(
            supabase_client,
            user_id=user_id,
            review_type=payload.review_type,
            target_date=payload.date,
            local_today=local_today,
            tz_name=tz,
        )
    except InsufficientDataError as exc:
        logger.info(
            "AI review skipped type=%s outcome=too_little_data dropped=0 model_ms=0",
            payload.review_type.value,
        )
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=str(exc),
        ) from None

    if not ai_provider.is_configured:
        logger.warning(
            "AI review unavailable type=%s outcome=missing_key dropped=0 model_ms=0",
            payload.review_type.value,
        )
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=_UNAVAILABLE_MESSAGE,
        )

    try:
        rate_limiter.check_and_reserve(user_id, tz)
    except RateLimitExceeded as exc:
        logger.info(
            "AI review rate-limited type=%s outcome=rate_limited dropped=0 model_ms=0",
            payload.review_type.value,
        )
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail=exc.detail,
        ) from None

    model_started = time.monotonic()
    try:
        review_text, dropped_count = await generate_review(
            provider=ai_provider,
            snapshot=snapshot,
        )
    except AIUnavailable:
        model_ms = round((time.monotonic() - model_started) * 1000)
        logger.warning(
            "AI review unavailable type=%s outcome=provider_unavailable dropped=0 model_ms=%d",
            payload.review_type.value,
            model_ms,
        )
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=_UNAVAILABLE_MESSAGE,
        ) from None

    model_ms = round((time.monotonic() - model_started) * 1000)
    upsert_row = {
        "id": row_id,
        "user_id": user_id,
        "review_type": payload.review_type.value,
        "date": date_str,
        "review_text": review_text,
        "scores": None,
        "input_snapshot": snapshot,
        "updated_at": utc_now().isoformat(),
    }
    saved_res = await (
        supabase_client.table("ai_reviews")
        .upsert(upsert_row, on_conflict="id")
        .execute()
    )
    if not saved_res.data:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Failed to save review")

    logger.info(
        "AI review generated type=%s outcome=ok dropped=%d model_ms=%d",
        payload.review_type.value,
        dropped_count,
        model_ms,
    )
    response.status_code = status.HTTP_200_OK if existing_row is not None else status.HTTP_201_CREATED
    return saved_res.data[0]
