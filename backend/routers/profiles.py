import logging
from fastapi import APIRouter, Depends, Header, HTTPException, status
from postgrest.exceptions import APIError
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.profiles import ProfileResponse, ProfileUpdate
from backend.services.calorie_calculator import PlanRefusedError, calculate_targets
from backend.services.dates import validate_timezone
from backend.services.exercise_names import seed_starter_exercises

logger = logging.getLogger("cutroute.profiles")

router = APIRouter(prefix="/api/profiles", tags=["profiles"])

_CARDIO_BUDGET_COL = "cardio_adds_to_budget"
_CARDIO_BUDGET_UNAVAILABLE_DETAIL = (
    "Counting cardio calories isn't available yet. The database needs an update."
)


def _is_missing_column_error(exc: APIError, column: str) -> bool:
    return exc.code in ("PGRST204", "42703") and column in (exc.message or "")

_TARGET_COLUMNS = (
    "maintenance_calories",
    "daily_calorie_target",
    "daily_protein_target_g",
    "daily_carbs_target_g",
    "daily_fat_target_g",
)

_PLAN_REQUIRED_FIELDS: tuple[tuple[str, str], ...] = (
    ("gender", "gender"),
    ("age", "age"),
    ("height_cm", "height"),
    ("weight_kg", "weight"),
    ("activity_level", "activity level"),
    ("goal", "goal"),
)


def _format_missing_fields(missing_labels: list[str]) -> str:
    if len(missing_labels) == 1:
        joined = missing_labels[0]
    elif len(missing_labels) == 2:
        joined = f"{missing_labels[0]} and {missing_labels[1]}"
    else:
        joined = ", ".join(missing_labels[:-1]) + f" and {missing_labels[-1]}"
    return f"Add your {joined} to work out your daily targets."


@router.get("/me", response_model=ProfileResponse)
async def get_profile(
    x_timezone: str | None = Header(None, alias="X-Timezone"),
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    res = await supabase_client.table("profiles").select("*").eq("id", user_id).execute()
    if res.data:
        return res.data[0]

    # First load / bootstrap: create a new profile for this user
    tz = "UTC"
    if x_timezone:
        try:
            tz = validate_timezone(x_timezone)
        except ValueError:
            tz = "UTC"

    new_profile = {
        "id": user_id,
        "email": current_user.get("email") or "",
        "timezone": tz,
        "onboarding_completed": False,
    }
    insert_res = await supabase_client.table("profiles").insert(new_profile).execute()
    await seed_starter_exercises(supabase_client, user_id)
    return insert_res.data[0]


@router.put("/me", response_model=ProfileResponse)
async def update_profile(
    profile_update: ProfileUpdate,
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    update_data = profile_update.model_dump(mode="json", exclude_unset=True)
    if not update_data:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Send at least one profile field to update.",
        )

    if "goal" in update_data and update_data["goal"] is None:
        for col in _TARGET_COLUMNS:
            update_data[col] = None

    try:
        res = await supabase_client.table("profiles").update(update_data).eq("id", user_id).execute()
    except APIError as exc:
        if _CARDIO_BUDGET_COL in update_data and _is_missing_column_error(exc, _CARDIO_BUDGET_COL):
            logger.warning(
                "Profile update rejected because column %s is missing (%s)",
                _CARDIO_BUDGET_COL,
                exc.code,
            )
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=_CARDIO_BUDGET_UNAVAILABLE_DETAIL,
            ) from exc
        raise
    if not res.data:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Profile not found")
    return res.data[0]


@router.post("/me/calculate-plan", response_model=ProfileResponse)
async def calculate_plan(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    res = await supabase_client.table("profiles").select("*").eq("id", user_id).execute()
    if not res.data:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Profile not found")

    profile = res.data[0]
    missing = [label for field, label in _PLAN_REQUIRED_FIELDS if profile.get(field) is None]
    if missing:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=_format_missing_fields(missing),
        )

    try:
        targets = calculate_targets(
            gender=profile["gender"],
            age=profile["age"],
            height_cm=profile["height_cm"],
            weight_kg=profile["weight_kg"],
            activity_level=profile["activity_level"],
            goal=profile["goal"],
            target_weight_kg=profile.get("target_weight_kg"),
            weekly_rate_kg=profile.get("weekly_rate_kg"),
        )
    except PlanRefusedError as e:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(e)) from e

    plan_update = {col: targets[col] for col in _TARGET_COLUMNS}
    upd_res = await supabase_client.table("profiles").update(plan_update).eq("id", user_id).execute()
    if not upd_res.data:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Profile not found")

    return {**upd_res.data[0], "floor_applied": targets["floor_applied"]}
