import math
import pytest
from pydantic import TypeAdapter, ValidationError
from backend.schemas.common import (
    MuscleGroup,
    MealType,
    MealSource,
    CardioType,
    Intensity,
    Gender,
    Goal,
    ActivityLevel,
    Age,
    HeightCm,
    WeightKg,
    Reps,
    SetWeightKg,
    Rpe,
    Name,
    Notes,
    MealCalories,
    MacroGrams,
    Steps,
    CardioDurationMinutes,
    CardioCalories,
    CardioDistanceKm,
    AGE_MIN,
    AGE_MAX,
    HEIGHT_CM_MIN,
    HEIGHT_CM_MAX,
    WEIGHT_KG_MIN,
    WEIGHT_KG_MAX,
    REPS_MAX,
    SET_WEIGHT_KG_MAX,
    SETS_PER_EXERCISE_MAX,
    NAME_MAX,
    NOTES_MAX,
    MEAL_CALORIES_MIN,
    MEAL_CALORIES_MAX,
    MACRO_GRAMS_MIN,
    MACRO_GRAMS_MAX,
    STEPS_MIN,
    STEPS_MAX,
    CARDIO_DURATION_MIN,
    CARDIO_DURATION_MAX,
    CARDIO_CALORIES_MIN,
    CARDIO_CALORIES_MAX,
    CARDIO_DISTANCE_KM_MIN,
    CARDIO_DISTANCE_KM_MAX,
)


def test_constants_defined():
    assert AGE_MIN == 18
    assert AGE_MAX == 100
    assert HEIGHT_CM_MIN == 120.0
    assert HEIGHT_CM_MAX == 230.0
    assert WEIGHT_KG_MIN == 35.0
    assert WEIGHT_KG_MAX == 300.0
    assert REPS_MAX == 100
    assert SET_WEIGHT_KG_MAX == 1000.0
    assert SETS_PER_EXERCISE_MAX == 20
    assert NAME_MAX == 100
    assert NOTES_MAX == 2000
    assert MEAL_CALORIES_MIN == 0
    assert MEAL_CALORIES_MAX == 5000
    assert MACRO_GRAMS_MIN == 0.0
    assert MACRO_GRAMS_MAX == 1000.0
    assert STEPS_MIN == 0
    assert STEPS_MAX == 100000
    assert CARDIO_DURATION_MIN == 1
    assert CARDIO_DURATION_MAX == 600
    assert CARDIO_CALORIES_MIN == 0
    assert CARDIO_CALORIES_MAX == 5000
    assert CARDIO_DISTANCE_KM_MIN == 0.0
    assert CARDIO_DISTANCE_KM_MAX == 500.0


def test_enum_values_match_spec():
    assert [e.value for e in MuscleGroup] == [
        "chest", "back", "lats", "traps", "shoulders", "rear_delts",
        "lower_back", "glutes", "quads", "hamstrings", "biceps",
        "triceps", "forearms", "abs", "obliques", "calves",
    ]
    assert [e.value for e in MealType] == [
        "breakfast", "lunch", "snack", "dinner", "beverage",
    ]
    assert [e.value for e in MealSource] == [
        "manual", "photo", "text", "repeat",
    ]
    assert [e.value for e in CardioType] == [
        "walking", "running", "cycling", "swimming", "other",
    ]
    assert [e.value for e in Intensity] == [
        "low", "moderate", "high",
    ]
    assert [e.value for e in Gender] == [
        "male", "female",
    ]
    assert [e.value for e in Goal] == [
        "lose_fat", "lose_weight", "hypertrophy", "maintenance",
    ]
    assert [e.value for e in ActivityLevel] == [
        "sedentary", "lightly_active", "moderately_active", "very_active", "athlete",
    ]


@pytest.mark.parametrize(
    "type_cls,val",
    [
        (Age, 18),
        (Age, 100),
        (HeightCm, 120.0),
        (HeightCm, 230.0),
        (WeightKg, 35.0),
        (WeightKg, 300.0),
        (Reps, 0),
        (Reps, 100),
        (SetWeightKg, 0.0),
        (SetWeightKg, 1000.0),
        (Rpe, 1),
        (Rpe, 10),
        (Name, "a"),
        (Name, "a" * 100),
        (Notes, ""),
        (Notes, "n" * 2000),
        (MealCalories, 0),
        (MealCalories, 5000),
        (MacroGrams, 0.0),
        (MacroGrams, 1000.0),
        (Steps, 0),
        (Steps, 100000),
        (CardioDurationMinutes, 1),
        (CardioDurationMinutes, 600),
        (CardioCalories, 0),
        (CardioCalories, 5000),
        (CardioDistanceKm, 0.0),
        (CardioDistanceKm, 500.0),
    ],
)
def test_valid_boundaries_accepted(type_cls, val):
    adapter = TypeAdapter(type_cls)
    res = adapter.validate_python(val)
    assert res == val


@pytest.mark.parametrize(
    "type_cls,val",
    [
        (Age, 17),
        (Age, 101),
        (HeightCm, 119.9),
        (HeightCm, 230.1),
        (HeightCm, math.nan),
        (HeightCm, math.inf),
        (HeightCm, -math.inf),
        (WeightKg, 34.9),
        (WeightKg, 300.1),
        (WeightKg, math.nan),
        (WeightKg, math.inf),
        (WeightKg, -math.inf),
        (Reps, -1),
        (Reps, 101),
        (SetWeightKg, -0.1),
        (SetWeightKg, 1000.1),
        (SetWeightKg, math.nan),
        (SetWeightKg, math.inf),
        (SetWeightKg, -math.inf),
        (Rpe, 0),
        (Rpe, 11),
        (Name, ""),
        (Name, "   "),
        (Name, "a" * 101),
        (Notes, "n" * 2001),
        (MealCalories, -1),
        (MealCalories, 5001),
        (MacroGrams, -0.1),
        (MacroGrams, 1000.1),
        (MacroGrams, math.nan),
        (MacroGrams, math.inf),
        (MacroGrams, -math.inf),
        (Steps, -1),
        (Steps, 100001),
        (CardioDurationMinutes, 0),
        (CardioDurationMinutes, 601),
        (CardioCalories, -1),
        (CardioCalories, 5001),
        (CardioDistanceKm, -0.1),
        (CardioDistanceKm, 500.1),
        (CardioDistanceKm, math.nan),
        (CardioDistanceKm, math.inf),
        (CardioDistanceKm, -math.inf),
    ],
)
def test_invalid_boundaries_rejected(type_cls, val):
    adapter = TypeAdapter(type_cls)
    with pytest.raises(ValidationError):
        adapter.validate_python(val)
