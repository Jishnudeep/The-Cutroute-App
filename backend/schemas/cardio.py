from datetime import date as date_type, datetime
from uuid import UUID
from pydantic import BaseModel, ConfigDict
from backend.schemas.common import (
    CardioCalories,
    CardioDistanceKm,
    CardioDurationMinutes,
    CardioType,
    Intensity,
    Steps,
)


class CardioSessionCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id: UUID | None = None
    activity_type: CardioType
    intensity: Intensity
    duration_minutes: CardioDurationMinutes
    calories_burned: CardioCalories | None = None
    distance_km: CardioDistanceKm | None = None
    date: date_type


class CardioSessionResponse(BaseModel):
    id: str
    user_id: str
    activity_type: CardioType | str | None = None
    intensity: Intensity | str | None = None
    duration_minutes: int
    calories_burned: int | None = None
    distance_km: float | None = None
    date: date_type
    created_at: datetime
    updated_at: datetime


class StepLogCreate(BaseModel):
    step_count: Steps
    date: date_type


class StepLogResponse(BaseModel):
    id: str
    user_id: str
    step_count: int
    date: date_type
    created_at: datetime
    updated_at: datetime
