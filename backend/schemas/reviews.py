from datetime import date as date_type, datetime
from pydantic import BaseModel, ConfigDict
from backend.schemas.common import ReviewType


class ReviewCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    review_type: ReviewType
    date: date_type
    redo: bool = False


class ReviewOut(BaseModel):
    id: str
    review_type: ReviewType
    date: date_type
    review_text: str
    created_at: datetime
    updated_at: datetime


class ReviewQuotaOut(BaseModel):
    daily_limit: int
    remaining: int
