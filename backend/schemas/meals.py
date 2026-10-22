from pydantic import BaseModel
from datetime import date, datetime

class MealCreate(BaseModel):
    name: str
    calories: int
    protein_g: float | None = None
    carbs_g: float | None = None
    fat_g: float | None = None
    fiber_g: float | None = None
    meal_type: str | None = None
    date: date

class MealResponse(MealCreate):
    id: str
    user_id: str
    created_at: datetime
    updated_at: datetime
