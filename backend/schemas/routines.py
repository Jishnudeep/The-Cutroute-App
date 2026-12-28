from pydantic import BaseModel, Field
from backend.schemas.common import Name, Notes, SetWeightKg


class RoutineExerciseIn(BaseModel):
    exercise_id: str
    sort_order: int
    target_sets: int = Field(ge=1, le=20)
    target_reps_min: int | None = Field(default=None, ge=0, le=100)
    target_reps_max: int | None = Field(default=None, ge=0, le=100)
    start_weight_kg: SetWeightKg | None = None
    superset_group: int | None = Field(default=None, ge=1, le=100)


class RoutineExerciseOut(BaseModel):
    id: str
    exercise_id: str
    name: str
    muscle_group: str
    sort_order: int
    target_sets: int
    target_reps_min: int | None = None
    target_reps_max: int | None = None
    start_weight_kg: float | None = None
    superset_group: int | None = None


class RoutineCreate(BaseModel):
    name: Name
    notes: Notes | None = None
    exercises: list[RoutineExerciseIn] = []


class RoutineUpdate(BaseModel):
    name: Name | None = None
    notes: Notes | None = None
    is_archived: bool | None = None
    exercises: list[RoutineExerciseIn] | None = None


class RoutineOut(BaseModel):
    id: str
    name: str
    notes: str | None = None
    is_archived: bool = False
    exercises: list[RoutineExerciseOut] = []
