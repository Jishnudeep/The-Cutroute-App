from pydantic import BaseModel
from datetime import datetime

class ExerciseCreate(BaseModel):
    name: str
    muscle_group: str | None = None
    equipment: str | None = None
    target_sets: int | None = None
    target_reps_min: int | None = None
    target_reps_max: int | None = None
    sort_order: int = 0

class ExerciseResponse(ExerciseCreate):
    id: str
    user_id: str
    routine_id: str
    created_at: datetime
    updated_at: datetime

class RoutineCreate(BaseModel):
    name: str
    notes: str | None = None

class RoutineResponse(RoutineCreate):
    id: str
    user_id: str
    is_archived: bool
    created_at: datetime
    updated_at: datetime
    exercises: list[ExerciseResponse] = []
