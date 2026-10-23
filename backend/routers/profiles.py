from fastapi import APIRouter, Depends, Header, HTTPException, status
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.profiles import ProfileResponse, ProfileUpdate
from backend.services.calorie_calculator import PlanRefusedError, calculate_targets
from backend.services.dates import validate_timezone
from backend.services.exercise_names import seed_starter_exercises

router = APIRouter(prefix="/api/profiles", tags=["profiles"])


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
    update_data = profile_update.model_dump(exclude_unset=True)

    res = await supabase_client.table("profiles").update(update_data).eq("id", user_id).execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Failed to update profile")
    return res.data[0]


@router.post("/me/calculate-plan", response_model=ProfileResponse)
async def calculate_plan(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client),
):
    user_id = current_user["user_id"]
    res = await supabase_client.table("profiles").select("*").eq("id", user_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Profile not found")

    profile = res.data[0]
    required_fields = ["gender", "age", "height_cm", "weight_kg", "activity_level", "goal"]

    for field in required_fields:
        if profile.get(field) is None:
            raise HTTPException(status_code=400, detail=f"Missing required field: {field}")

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
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(e))

    res = await supabase_client.table("profiles").update(targets).eq("id", user_id).execute()
    return res.data[0]
