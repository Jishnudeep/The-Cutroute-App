from pydantic import BaseModel
from datetime import datetime
from typing import Literal

# Literals matching database and calorie calculator expected values
GenderType = Literal["male", "female"]
GoalType = Literal["lose_fat", "lose_weight", "hypertrophy", "maintenance"]
ActivityLevelType = Literal["sedentary", "lightly_active", "moderately_active", "very_active", "athlete"]

class ProfileBase(BaseModel):
    name: str | None = None
    avatar_url: str | None = None
    gender: GenderType | None = None
    age: int | None = None
    height_cm: float | None = None
    weight_kg: float | None = None
    goal_type: str | None = None
    target_weight_kg: float | None = None
    goal: GoalType | None = None
    activity_level: ActivityLevelType | None = None
    step_goal: int | None = 10000

class ProfileUpdate(ProfileBase):
    onboarding_completed: bool | None = None

class ProfileResponse(ProfileBase):
    id: str
    email: str
    maintenance_calories: int | None = None
    daily_calorie_target: int | None = None
    daily_protein_target_g: int | None = None
    daily_carbs_target_g: int | None = None
    daily_fat_target_g: int | None = None
    onboarding_completed: bool
    created_at: datetime
    updated_at: datetime
