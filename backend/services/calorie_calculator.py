import math
from typing import TypedDict
from backend.schemas.common import ActivityLevel, Gender, Goal


class PlanRefusedError(Exception):
    """Raised when a calculated calorie plan violates medical safety constraints."""
    pass


class CalorieTargets(TypedDict):
    maintenance_calories: int
    daily_calorie_target: int
    daily_protein_target_g: int
    daily_fat_target_g: int
    daily_carbs_target_g: int
    floor_applied: bool
    weekly_rate_kg: float


def _min_healthy_weight_kg(height_cm: float) -> int:
    height_m = height_cm / 100.0
    min_kg = math.ceil(18.5 * height_m * height_m)
    while (min_kg - 1) / (height_m * height_m) >= 18.5:
        min_kg -= 1
    while min_kg / (height_m * height_m) < 18.5:
        min_kg += 1
    return min_kg


def calculate_targets(
    gender: Gender | str,
    age: int,
    height_cm: float,
    weight_kg: float,
    activity_level: ActivityLevel | str,
    goal: Goal | str,
    target_weight_kg: float | None = None,
    weekly_rate_kg: float | None = None,
) -> CalorieTargets:
    goal_str = str(goal).lower()

    # 1. Current weight check for lose goals (before target weight checks)
    if "lose" in goal_str and weight_kg < _min_healthy_weight_kg(height_cm):
        raise PlanRefusedError(
            "Your weight is already below the healthy range for your height, so we can't work out a plan to lose more. Choose another goal."
        )

    # 2. Target BMI check
    if target_weight_kg is not None:
        height_m = height_cm / 100.0
        bmi = target_weight_kg / (height_m * height_m)
        if bmi < 18.5:
            min_kg = _min_healthy_weight_kg(height_cm)
            raise PlanRefusedError(
                f"That target weight is below the healthy range for your height. Choose {min_kg} kg or more."
            )

    # 3. Goal vs Target Weight check
    if "lose" in goal_str:
        if target_weight_kg is not None and target_weight_kg >= weight_kg:
            raise PlanRefusedError(
                "Your target weight needs to be lower than your current weight to lose weight."
            )

    # 3. Mifflin-St Jeor Equation
    gender_str = str(gender).lower()
    if gender_str in ("male", Gender.MALE):
        bmr = (10 * weight_kg) + (6.25 * height_cm) - (5 * age) + 5
        floor = 1500
    else:
        bmr = (10 * weight_kg) + (6.25 * height_cm) - (5 * age) - 161
        floor = 1200

    activity_multipliers = {
        "sedentary": 1.2,
        "lightly_active": 1.375,
        "moderately_active": 1.55,
        "very_active": 1.725,
        "athlete": 1.9,
    }
    level_key = str(activity_level).lower()
    multiplier = activity_multipliers.get(level_key, 1.2)
    tdee = int(bmr * multiplier)

    # 4. Deficit and Rate rules
    max_weekly_rate = min(1.0, 0.01 * weight_kg)
    if "lose" in goal_str:
        if weekly_rate_kg is None or weekly_rate_kg <= 0:
            effective_rate = min(0.5, max_weekly_rate)
        else:
            effective_rate = min(weekly_rate_kg, max_weekly_rate)
        daily_deficit = round(effective_rate * 7700 / 7)
        unadjusted_target = tdee - daily_deficit
        actual_weekly_rate = effective_rate
    elif goal_str in ("hypertrophy", Goal.HYPERTROPHY):
        unadjusted_target = tdee + 300
        actual_weekly_rate = weekly_rate_kg or 0.0
    else:  # maintenance
        unadjusted_target = tdee
        actual_weekly_rate = 0.0

    # 5. Floor constraint
    if unadjusted_target < floor:
        daily_calorie_target = floor
        floor_applied = True
    else:
        daily_calorie_target = unadjusted_target
        floor_applied = False

    # 6. Macros
    # Protein: 2.0g per kg of bodyweight
    protein_target = int(weight_kg * 2.0)
    protein_cals = protein_target * 4

    # Fat: 25% of total calories
    fat_cals = int(daily_calorie_target * 0.25)
    fat_target = int(fat_cals / 9)

    # Carbs: remainder floored at 0
    carb_cals = daily_calorie_target - protein_cals - fat_cals
    carb_target = max(0, int(carb_cals / 4))

    return {
        "maintenance_calories": tdee,
        "daily_calorie_target": daily_calorie_target,
        "daily_protein_target_g": protein_target,
        "daily_fat_target_g": fat_target,
        "daily_carbs_target_g": carb_target,
        "floor_applied": floor_applied,
        "weekly_rate_kg": actual_weekly_rate,
    }
