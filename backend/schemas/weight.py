from datetime import date, datetime
from typing import Literal
from pydantic import BaseModel
from backend.schemas.common import WeightKg


class WeightLogCreate(BaseModel):
    weight_kg: WeightKg
    date: date


class WeightLogResponse(BaseModel):
    id: str
    user_id: str
    weight_kg: float
    date: date
    created_at: datetime
    updated_at: datetime


class WeightTrendPointOut(BaseModel):
    date: str
    weight_kg: float
    trend_kg: float


class WeightChangeOut(BaseModel):
    days: int
    change_kg: float


class WeightPaceOut(BaseModel):
    status: Literal["on_pace", "ahead", "behind"] | None = None
    planned_weekly_rate_kg: float


class WeightProjectionOut(BaseModel):
    date: str | None = None
    reason: Literal[
        "stale",
        "no_target",
        "reached",
        "need_weigh_ins",
        "need_days",
        "not_heading",
        "too_far",
    ] | None = None
    weigh_ins_needed: int = 0
    days_needed: int = 0


class WeightTrendOut(BaseModel):
    points: list[WeightTrendPointOut]
    trend_kg: float | None = None
    latest_weight_kg: float | None = None
    latest_date: str | None = None
    stale: bool
    average_7d_kg: float | None = None
    weekly_rate_kg: float | None = None
    changes: list[WeightChangeOut]
    target_weight_kg: float | None = None
    to_target_kg: float | None = None
    target_reached: bool
    pace: WeightPaceOut | None = None
    projection: WeightProjectionOut
