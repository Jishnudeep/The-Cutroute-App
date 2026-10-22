from typing import Literal, TypedDict

class CalorieTargets(TypedDict):
    maintenance_calories: int
    daily_calorie_target: int
    daily_protein_target_g: int
    daily_fat_target_g: int
    daily_carbs_target_g: int

def calculate_targets(
    gender: Literal["male", "female"],
    age: int,
    height_cm: float,
    weight_kg: float,
    activity_level: Literal["sedentary", "lightly_active", "moderately_active", "very_active", "athlete"],
    goal: Literal["lose_fat", "lose_weight", "hypertrophy", "maintenance"],
) -> CalorieTargets:
    # Mifflin-St Jeor Equation
    # Men: (10 x weight in kg) + (6.25 x height in cm) - (5 x age in years) + 5
    # Women: (10 x weight in kg) + (6.25 x height in cm) - (5 x age in years) - 161
    
    if gender.lower() == 'male':
        bmr = (10 * weight_kg) + (6.25 * height_cm) - (5 * age) + 5
    else:
        bmr = (10 * weight_kg) + (6.25 * height_cm) - (5 * age) - 161

    activity_multipliers = {
        'sedentary': 1.2,
        'lightly_active': 1.375,
        'moderately_active': 1.55,
        'very_active': 1.725,
        'athlete': 1.9
    }
    
    multiplier = activity_multipliers.get(activity_level, 1.2)
    tdee = int(bmr * multiplier)
    
    # Goal adjustments
    goal_adjustments = {
        'lose_fat': -500,
        'lose_weight': -500,
        'hypertrophy': 300,
        'maintenance': 0
    }
    
    daily_calorie_target = tdee + goal_adjustments.get(goal, 0)
    
    # Macro split:
    # Protein: 2.2g per kg of bodyweight
    protein_target = int(weight_kg * 2.2)
    protein_cals = protein_target * 4
    
    # Fat: 25% of total calories
    fat_cals = int(daily_calorie_target * 0.25)
    fat_target = int(fat_cals / 9)
    
    # Carbs: remainder
    carb_cals = daily_calorie_target - protein_cals - fat_cals
    carb_target = int(carb_cals / 4)
    
    return {
        "maintenance_calories": tdee,
        "daily_calorie_target": daily_calorie_target,
        "daily_protein_target_g": protein_target,
        "daily_fat_target_g": fat_target,
        "daily_carbs_target_g": carb_target
    }
