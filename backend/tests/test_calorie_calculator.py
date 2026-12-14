import pytest
from backend.schemas.common import ActivityLevel, Gender, Goal
from backend.services.calorie_calculator import (
    CalorieTargets,
    PlanRefusedError,
    calculate_targets,
)


def test_standard_male_plan():
    # male 30 y, 180 cm, 80 kg, moderately_active, lose_fat, rate 0.5
    # BMR: 10*80 + 6.25*180 - 5*30 + 5 = 1780. TDEE: 1780 * 1.55 = 2759.
    # Deficit: 0.5 * 7700 / 7 = 550. Target: 2759 - 550 = 2209.
    targets = calculate_targets(
        gender=Gender.MALE,
        age=30,
        height_cm=180.0,
        weight_kg=80.0,
        activity_level=ActivityLevel.MODERATELY_ACTIVE,
        goal=Goal.LOSE_FAT,
        weekly_rate_kg=0.5,
    )
    assert targets["maintenance_calories"] == 2759
    assert targets["daily_calorie_target"] == 2209
    assert targets["weekly_rate_kg"] == 0.5
    assert targets["floor_applied"] is False
    assert targets["daily_protein_target_g"] == 160  # int(80 * 2.0)


def test_weekly_rate_capped_at_one_percent_body_weight():
    # 55 kg female at rate 1.0 is capped to min(1.0, 0.01 * 55) = 0.55 kg/week
    targets = calculate_targets(
        gender=Gender.FEMALE,
        age=25,
        height_cm=165.0,
        weight_kg=55.0,
        activity_level=ActivityLevel.LIGHTLY_ACTIVE,
        goal=Goal.LOSE_WEIGHT,
        weekly_rate_kg=1.0,
    )
    assert targets["weekly_rate_kg"] == 0.55


def test_calorie_floor_applied_for_female():
    # Plan that would fall under 1,200 returns 1,200 with floor_applied is True
    targets = calculate_targets(
        gender=Gender.FEMALE,
        age=25,
        height_cm=150.0,
        weight_kg=45.0,
        activity_level=ActivityLevel.SEDENTARY,
        goal=Goal.LOSE_FAT,
        weekly_rate_kg=0.45,
    )
    assert targets["daily_calorie_target"] == 1200
    assert targets["floor_applied"] is True


def test_high_weight_male_carbs_never_negative():
    # 150 kg male at 1,500 kcal floor never returns negative daily_carbs_target_g
    targets = calculate_targets(
        gender=Gender.MALE,
        age=40,
        height_cm=170.0,
        weight_kg=150.0,
        activity_level=ActivityLevel.SEDENTARY,
        goal=Goal.LOSE_FAT,
        weekly_rate_kg=1.0,
    )
    assert targets["daily_calorie_target"] >= 1500
    assert targets["daily_carbs_target_g"] >= 0


def test_target_bmi_under_18_5_refused():
    # Target 50 kg at 180 cm: BMI = 50 / (1.8^2) = 15.43 < 18.5
    with pytest.raises(PlanRefusedError):
        calculate_targets(
            gender=Gender.MALE,
            age=25,
            height_cm=180.0,
            weight_kg=80.0,
            activity_level=ActivityLevel.MODERATELY_ACTIVE,
            goal=Goal.LOSE_FAT,
            target_weight_kg=50.0,
        )


def test_lose_goal_with_target_above_current_refused():
    # lose_fat with target 85 at current 80 raises PlanRefusedError
    with pytest.raises(PlanRefusedError):
        calculate_targets(
            gender=Gender.MALE,
            age=25,
            height_cm=180.0,
            weight_kg=80.0,
            activity_level=ActivityLevel.MODERATELY_ACTIVE,
            goal=Goal.LOSE_FAT,
            target_weight_kg=85.0,
        )


def test_protein_is_two_grams_per_kg():
    targets = calculate_targets(
        gender=Gender.MALE,
        age=30,
        height_cm=175.0,
        weight_kg=75.5,
        activity_level=ActivityLevel.SEDENTARY,
        goal=Goal.MAINTENANCE,
    )
    assert targets["daily_protein_target_g"] == int(75.5 * 2.0)


@pytest.mark.parametrize("rate", [0.0, -0.5])
def test_lose_goal_with_non_positive_weekly_rate_uses_default_rate(rate):
    # male 30 y, 180 cm, 80 kg, moderately_active -> TDEE 2759.
    # Default rate = min(0.5, 0.01*80) = 0.5 -> deficit 550 -> 2209.
    targets = calculate_targets(
        gender=Gender.MALE,
        age=30,
        height_cm=180.0,
        weight_kg=80.0,
        activity_level=ActivityLevel.MODERATELY_ACTIVE,
        goal=Goal.LOSE_FAT,
        weekly_rate_kg=rate,
    )
    assert targets["daily_calorie_target"] == 2209
    assert targets["weekly_rate_kg"] == 0.5


@pytest.mark.parametrize(
    "height_cm, expected_min_kg",
    [
        (180.0, 60),
        (165.0, 51),
        (200.0, 74),
    ],
)
def test_target_bmi_boundary_smallest_whole_kg_accepted_and_one_less_refused(height_cm, expected_min_kg):
    # One less than smallest whole kg is refused with the rounded-up message
    with pytest.raises(PlanRefusedError) as exc_info:
        calculate_targets(
            gender=Gender.MALE,
            age=25,
            height_cm=height_cm,
            weight_kg=90.0,
            activity_level=ActivityLevel.MODERATELY_ACTIVE,
            goal=Goal.LOSE_FAT,
            target_weight_kg=float(expected_min_kg - 1),
        )
    assert (
        str(exc_info.value)
        == f"That target weight is below the healthy range for your height. Choose {expected_min_kg} kg or more."
    )

    # Smallest whole kg is accepted
    targets = calculate_targets(
        gender=Gender.MALE,
        age=25,
        height_cm=height_cm,
        weight_kg=90.0,
        activity_level=ActivityLevel.MODERATELY_ACTIVE,
        goal=Goal.LOSE_FAT,
        target_weight_kg=float(expected_min_kg),
    )
    assert targets["daily_calorie_target"] > 0


def test_lose_goal_with_target_above_current_uses_plain_message():
    with pytest.raises(PlanRefusedError) as exc_info:
        calculate_targets(
            gender=Gender.MALE,
            age=25,
            height_cm=180.0,
            weight_kg=80.0,
            activity_level=ActivityLevel.MODERATELY_ACTIVE,
            goal=Goal.LOSE_FAT,
            target_weight_kg=80.0,
        )
    assert str(exc_info.value) == "Your target weight needs to be lower than your current weight to lose weight."
