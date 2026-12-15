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
MEAL_CALORIES_MIN: int = 0
MEAL_CALORIES_MAX: int = 5000
MACRO_GRAMS_MIN: float = 0.0
MACRO_GRAMS_MAX: float = 1000.0
STEPS_MIN: int = 0
STEPS_MAX: int = 100000
CARDIO_DURATION_MIN: int = 1
CARDIO_DURATION_MAX: int = 600
CARDIO_CALORIES_MIN: int = 0
CARDIO_CALORIES_MAX: int = 5000
CARDIO_DISTANCE_KM_MIN: float = 0.0
CARDIO_DISTANCE_KM_MAX: float = 500.0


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


class MealSource(StrEnum):
    MANUAL = "manual"
    PHOTO = "photo"
    TEXT = "text"
    REPEAT = "repeat"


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


class ReviewType(StrEnum):
    DAILY_WORKOUT = "daily_workout"
    DAILY_MEAL = "daily_meal"
    WEEKLY = "weekly"


# Annotated Pydantic types with strict bounds
Age = Annotated[int, Field(ge=AGE_MIN, le=AGE_MAX)]
HeightCm = Annotated[float, Field(ge=HEIGHT_CM_MIN, le=HEIGHT_CM_MAX, allow_inf_nan=False)]
WeightKg = Annotated[float, Field(ge=WEIGHT_KG_MIN, le=WEIGHT_KG_MAX, allow_inf_nan=False)]
Reps = Annotated[int, Field(ge=0, le=REPS_MAX)]
SetWeightKg = Annotated[float, Field(ge=0.0, le=SET_WEIGHT_KG_MAX, allow_inf_nan=False)]
Rpe = Annotated[int, Field(ge=1, le=10)]
Name = Annotated[str, StringConstraints(min_length=1, max_length=NAME_MAX, strip_whitespace=True)]
Notes = Annotated[str, StringConstraints(max_length=NOTES_MAX)]
MealCalories = Annotated[int, Field(ge=MEAL_CALORIES_MIN, le=MEAL_CALORIES_MAX)]
MacroGrams = Annotated[float, Field(ge=MACRO_GRAMS_MIN, le=MACRO_GRAMS_MAX, allow_inf_nan=False)]
Steps = Annotated[int, Field(ge=STEPS_MIN, le=STEPS_MAX)]
CardioDurationMinutes = Annotated[int, Field(ge=CARDIO_DURATION_MIN, le=CARDIO_DURATION_MAX)]
CardioCalories = Annotated[int, Field(ge=CARDIO_CALORIES_MIN, le=CARDIO_CALORIES_MAX)]
CardioDistanceKm = Annotated[float, Field(ge=CARDIO_DISTANCE_KM_MIN, le=CARDIO_DISTANCE_KM_MAX, allow_inf_nan=False)]
