from pydantic import BaseModel
from datetime import date, datetime

class WeightLogCreate(BaseModel):
    weight_kg: float
    date: date

class WeightLogResponse(BaseModel):
    id: str
    user_id: str
    weight_kg: float
    date: date
    created_at: datetime
    updated_at: datetime
