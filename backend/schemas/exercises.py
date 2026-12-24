from pydantic import BaseModel
from backend.schemas.common import MuscleGroup, Name


class ExerciseCreate(BaseModel):
    name: Name
    muscle_group: MuscleGroup
    equipment: str | None = None


class ExerciseUpdate(BaseModel):
    name: Name | None = None
    muscle_group: MuscleGroup | None = None
    equipment: str | None = None
    is_archived: bool | None = None


class ExerciseOut(BaseModel):
    id: str
    name: str
    muscle_group: str
    equipment: str | None = None
    is_archived: bool = False


class LiftPointOut(BaseModel):
    session_id: str
    local_date: str
    top_weight_kg: float
    top_reps: int


class LiftExerciseOut(BaseModel):
    exercise_id: str
    name: str
    muscle_group: str
    bodyweight: bool
    points: list[LiftPointOut]
