from pydantic import BaseModel, Field
from datetime import datetime

class WorkoutSessionCreate(BaseModel):
    routine_id: str | None = None
    start_time: datetime | None = None

class WorkoutSessionResponse(BaseModel):
    id: str
    user_id: str
    routine_id: str | None = None
    start_time: datetime
    end_time: datetime | None = None
    status: str
    created_at: datetime
    updated_at: datetime

class WorkoutSetCreate(BaseModel):
    exercise_id: str | None = None
    set_number: int
    reps: int | None = None
    weight_kg: float | None = None
    completed: bool = False

class WorkoutSetResponse(WorkoutSetCreate):
    id: str
    user_id: str
    session_id: str
    created_at: datetime
    updated_at: datetime

class WorkoutFeedbackCreate(BaseModel):
    rpe: int = Field(..., ge=1, le=10)
    rpe_descriptor: str
    private_note: str | None = None
    affected_muscle_groups: list[str]

class WorkoutFeedbackResponse(WorkoutFeedbackCreate):
    id: str
    user_id: str
    session_id: str
    created_at: datetime
    updated_at: datetime

class MuscleRecoveryStateResponse(BaseModel):
    id: str | None = None
    user_id: str
    muscle_group: str
    last_session_id: str | None = None
    last_trained_at: datetime | None = None
    last_rpe: int | None = None
    full_recovery_at: datetime | None = None
    base_recovery_hours: int
    effective_recovery_hours: float
    recovery_pct: float
    created_at: datetime | None = None
    updated_at: datetime | None = None
