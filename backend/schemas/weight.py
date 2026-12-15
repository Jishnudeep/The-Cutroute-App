from datetime import date, datetime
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
