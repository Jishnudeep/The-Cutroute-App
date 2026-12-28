from datetime import datetime
from typing import Annotated
from pydantic import BaseModel, Field, field_validator, model_validator
from backend.schemas.common import MuscleGroup, Notes, Reps, Rpe, SetWeightKg
from backend.services.workout_stats import HistoryPoint


class WorkoutStart(BaseModel):
    routine_id: str | None = None
    client_id: str
    start_time: datetime | None = None


# Backward compatibility alias
WorkoutSessionCreate = WorkoutStart


class SetIn(BaseModel):
    client_id: str
    exercise_id: str
    set_number: int
    drop_index: int = Field(default=0, ge=0, le=20)
    superset_group: int | None = Field(default=None, ge=1, le=100)
    reps: Reps
    weight_kg: SetWeightKg
    rest_seconds: Annotated[int, Field(ge=0, le=3600)] | None = None
    completed: bool = True


class SetPatch(BaseModel):
    reps: Reps | None = None
    weight_kg: SetWeightKg | None = None

    @model_validator(mode="after")
    def require_at_least_one_field(self) -> "SetPatch":
        if self.reps is None and self.weight_kg is None:
            raise ValueError("Provide reps or weight_kg.")
        return self


class SetOut(BaseModel):
    id: str
    session_id: str
    user_id: str | None = None
    exercise_id: str
    exercise_name: str
    set_number: int
    drop_index: int = 0
    superset_group: int | None = None
    reps: int | None = None
    weight_kg: float | None = None
    rest_seconds: int | None = None
    completed: bool = True
    client_id: str | None = None
    logged_at: datetime | str | None = None
    created_at: datetime | str | None = None
    updated_at: datetime | str | None = None

    @field_validator("drop_index", mode="before")
    @classmethod
    def _default_drop_index(cls, value: int | None) -> int:
        return 0 if value is None else value


WorkoutSetCreate = SetIn
WorkoutSetResponse = SetOut


class WorkoutSessionOut(BaseModel):
    id: str
    user_id: str | None = None
    routine_id: str | None = None
    routine_name: str | None = None
    client_id: str | None = None
    start_time: datetime | str
    end_time: datetime | str | None = None
    status: str
    local_date: str
    duration_minutes: int | None = None
    sets: list[SetOut] = []
    created_at: datetime | str | None = None
    updated_at: datetime | str | None = None


class WorkoutDetailOut(WorkoutSessionOut):
    effort: int | None = None
    effort_label: str | None = None
    private_note: str | None = None
    record_exercise_ids: list[str] = []


WorkoutSessionResponse = WorkoutSessionOut


class FinishOut(BaseModel):
    session: WorkoutSessionOut
    sets_logged: int
    duration_minutes: int
    muscle_groups: list[MuscleGroup]


class PreviousSetOut(BaseModel):
    set_number: int
    drop_index: int = 0
    reps: int
    weight_kg: float

    @field_validator("drop_index", mode="before")
    @classmethod
    def _default_drop_index(cls, value: int | None) -> int:
        return 0 if value is None else value


class PreviousOut(BaseModel):
    local_date: str
    sets: list[PreviousSetOut]


class FeedbackIn(BaseModel):
    rpe: Rpe
    private_note: Notes | None = None


class FeedbackOut(BaseModel):
    id: str
    session_id: str
    rpe: int
    rpe_descriptor: str
    affected_muscle_groups: list[str]
    created_at: datetime | str | None = None


class WorkoutFeedbackCreate(BaseModel):
    rpe: int = Field(..., ge=1, le=10)
    rpe_descriptor: str
    private_note: str | None = None
    affected_muscle_groups: list[str]


class WorkoutFeedbackResponse(FeedbackOut):
    pass


class MuscleRecoveryStateOut(BaseModel):
    id: str | None = None
    user_id: str
    muscle_group: str
    last_session_id: str | None = None
    last_trained_at: datetime | str | None = None
    last_rpe: int | None = None
    full_recovery_at: datetime | str | None = None
    base_recovery_hours: int
    effective_recovery_hours: float
    recovery_pct: float
    created_at: datetime | str | None = None
    updated_at: datetime | str | None = None


MuscleRecoveryStateResponse = MuscleRecoveryStateOut


class WorkoutWeekStatsOut(BaseModel):
    week_start: str
    volume_kg: float
    sets: int
    minutes: int
    sessions: int


class WorkoutWindowTotalsOut(BaseModel):
    volume_kg: float
    sets: int
    minutes: int
    sessions: int


class MuscleVolumeOut(BaseModel):
    muscle_group: str
    sets_7d: int
    avg_sets_4w: float | None = None


class WorkoutStatsOut(BaseModel):
    weeks: list[WorkoutWeekStatsOut]
    last_7_days: WorkoutWindowTotalsOut
    muscles: list[MuscleVolumeOut]
    first_workout_date: str | None = None
