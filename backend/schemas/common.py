from enum import StrEnum
from typing import Annotated
from pydantic import Field, StringConstraints

# Constants
AGE_MIN: int = 18
AGE_MAX: int = 100
HEIGHT_CM_MIN: float = 120.0
HEIGHT_CM_MAX: float = 230.0
WEIGHT_KG_MIN: float = 35.0
WEIGHT_KG_MAX: float = 300.0
REPS_MAX: int = 100
SET_WEIGHT_KG_MAX: float = 1000.0
SETS_PER_EXERCISE_MAX: int = 20
NAME_MAX: int = 100
NOTES_MAX: int = 2000


# Closed lists (StrEnums)
class MuscleGroup(StrEnum):
    CHEST = "chest"
    BACK = "back"
    LATS = "lats"
    TRAPS = "traps"
    SHOULDERS = "shoulders"
    REAR_DELTS = "rear_delts"
    LOWER_BACK = "lower_back"
    GLUTES = "glutes"
    QUADS = "quads"
    HAMSTRINGS = "hamstrings"
    BICEPS = "biceps"
    TRICEPS = "triceps"
    FOREARMS = "forearms"
    ABS = "abs"
    OBLIQUES = "obliques"
    CALVES = "calves"


class MealType(StrEnum):
    BREAKFAST = "breakfast"
    LUNCH = "lunch"
    SNACK = "snack"
    DINNER = "dinner"
    BEVERAGE = "beverage"


class CardioType(StrEnum):
    WALKING = "walking"
    RUNNING = "running"
    CYCLING = "cycling"
    SWIMMING = "swimming"
    OTHER = "other"


class Intensity(StrEnum):
    LOW = "low"
    MODERATE = "moderate"
    HIGH = "high"


class Gender(StrEnum):
    MALE = "male"
    FEMALE = "female"


class Goal(StrEnum):
    LOSE_FAT = "lose_fat"
    LOSE_WEIGHT = "lose_weight"
    HYPERTROPHY = "hypertrophy"
    MAINTENANCE = "maintenance"


class ActivityLevel(StrEnum):
    SEDENTARY = "sedentary"
    LIGHTLY_ACTIVE = "lightly_active"
    MODERATELY_ACTIVE = "moderately_active"
    VERY_ACTIVE = "very_active"
    ATHLETE = "athlete"


# Annotated Pydantic types with strict bounds
Age = Annotated[int, Field(ge=AGE_MIN, le=AGE_MAX)]
HeightCm = Annotated[float, Field(ge=HEIGHT_CM_MIN, le=HEIGHT_CM_MAX)]
WeightKg = Annotated[float, Field(ge=WEIGHT_KG_MIN, le=WEIGHT_KG_MAX)]
Reps = Annotated[int, Field(ge=0, le=REPS_MAX)]
SetWeightKg = Annotated[float, Field(ge=0.0, le=SET_WEIGHT_KG_MAX)]
Rpe = Annotated[int, Field(ge=1, le=10)]
Name = Annotated[str, StringConstraints(min_length=1, max_length=NAME_MAX, strip_whitespace=True)]
Notes = Annotated[str, StringConstraints(max_length=NOTES_MAX)]
