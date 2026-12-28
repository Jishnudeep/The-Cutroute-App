from datetime import date as date_type, datetime
from typing import Literal
from uuid import UUID
from pydantic import AwareDatetime, BaseModel, Field, field_validator, model_validator
from backend.schemas.common import MacroGrams, MealCalories, MealSource, MealType, Name


class MealCreate(BaseModel):
    id: UUID | None = None
    name: Name
    calories: MealCalories
    protein_g: MacroGrams
    carbs_g: MacroGrams
    fat_g: MacroGrams
    fiber_g: MacroGrams | None = None
    meal_type: MealType
    date: date_type
    source: MealSource = MealSource.MANUAL
    logged_at: AwareDatetime | None = None


class MealUpdate(BaseModel):
    name: Name | None = None
    calories: MealCalories | None = None
    protein_g: MacroGrams | None = None
    carbs_g: MacroGrams | None = None
    fat_g: MacroGrams | None = None
    fiber_g: MacroGrams | None = None
    meal_type: MealType | None = None
    date: date_type | None = None

    @field_validator("name", "calories", "protein_g", "carbs_g", "fat_g", "meal_type", "date", mode="before")
    @classmethod
    def reject_null_for_required_fields(cls, value):
        if value is None:
            raise ValueError("This field cannot be null.")
        return value

    @model_validator(mode="after")
    def require_at_least_one_field(self):
        if not self.model_fields_set:
            raise ValueError("Provide at least one field to update.")
        return self


class MealResponse(BaseModel):
    id: str
    user_id: str
    name: str
    calories: int
    protein_g: float | None = None
    carbs_g: float | None = None
    fat_g: float | None = None
    fiber_g: float | None = None
    meal_type: MealType | str | None = None
    date: date_type
    source: MealSource | str | None = MealSource.MANUAL
    logged_at: datetime | None = None
    created_at: datetime
    updated_at: datetime


class MealTargets(BaseModel):
    daily_calorie_target: int | None = None
    daily_protein_target_g: int | None = None
    daily_carbs_target_g: int | None = None
    daily_fat_target_g: int | None = None


class MealConsumed(BaseModel):
    calories: int
    protein_g: float
    carbs_g: float
    fat_g: float
    fiber_g: float
    meal_count: int
    fiber_meal_count: int


class MealDailyOut(BaseModel):
    date: date_type
    calories: int
    protein_g: float
    carbs_g: float
    fat_g: float
    fiber_g: float | None = None
    meal_count: int
    fiber_meal_count: int


class MealSummaryResponse(BaseModel):
    date: date_type
    targets: MealTargets | None = None
    consumed: MealConsumed
    cardio_adds_to_budget: bool = False
    cardio_kcal: int = 0


class EstimatedDish(BaseModel):
    name: Name
    calories: MealCalories
    protein_g: MacroGrams
    carbs_g: MacroGrams
    fat_g: MacroGrams


class EstimatedTotals(BaseModel):
    calories: MealCalories
    protein_g: MacroGrams
    carbs_g: MacroGrams
    fat_g: MacroGrams


MAX_ESTIMATE_SOURCES = 3


class EstimateSource(BaseModel):
    title: str
    url: str


class MealEstimateResponse(BaseModel):
    dishes: list[EstimatedDish]
    total: EstimatedTotals
    confidence: Literal["low", "medium", "high"]
    source: Literal[MealSource.PHOTO, MealSource.TEXT]
    sources: list[EstimateSource] = Field(default_factory=list, max_length=MAX_ESTIMATE_SOURCES)
    search_suggestions_html: str | None = None
