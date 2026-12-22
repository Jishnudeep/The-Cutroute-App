from datetime import datetime
from typing import Annotated
from pydantic import BaseModel, Field, field_validator
from backend.schemas.common import (
    ActivityLevel,
    Age,
    Gender,
    Goal,
    HeightCm,
    Name,
    WeightKg,
)
from backend.services.dates import validate_timezone


WeeklyRateKg = Annotated[float, Field(gt=0.0, le=1.0, allow_inf_nan=False)]
StepGoal = Annotated[int, Field(ge=1, le=100000)]


class ProfileBase(BaseModel):
    name: Name | None = None
    avatar_url: str | None = None
    gender: Gender | None = None
    age: Age | None = None
    height_cm: HeightCm | None = None
    weight_kg: WeightKg | None = None
    goal_type: str | None = None
    target_weight_kg: WeightKg | None = None
    goal: Goal | None = None
    activity_level: ActivityLevel | None = None
    weekly_rate_kg: float | None = None
    timezone: str | None = None
    step_goal: int | None = 10000

    @field_validator("timezone")
    @classmethod
    def check_timezone(cls, v: str | None) -> str | None:
        if v is not None:
            return validate_timezone(v)
        return v


class ProfileUpdate(ProfileBase):
    weekly_rate_kg: WeeklyRateKg | None = None
    step_goal: StepGoal | None = None
    onboarding_completed: bool | None = None


class ProfileResponse(ProfileBase):
    id: str
    email: str
    maintenance_calories: int | None = None
    daily_calorie_target: int | None = None
    daily_protein_target_g: int | None = None
    daily_carbs_target_g: int | None = None
    daily_fat_target_g: int | None = None
    floor_applied: bool | None = None
    onboarding_completed: bool
    created_at: datetime
    updated_at: datetime
