from pydantic import BaseModel
from datetime import date, datetime

class CardioSessionCreate(BaseModel):
    type: str
    duration_minutes: int
    calories_burned: int | None = None
    distance_km: float | None = None
    date: date

class CardioSessionResponse(CardioSessionCreate):
    id: str
    user_id: str
    created_at: datetime
    updated_at: datetime

class StepLogCreate(BaseModel):
    step_count: int
    date: date

class StepLogResponse(StepLogCreate):
    id: str
    user_id: str
    created_at: datetime
    updated_at: datetime
