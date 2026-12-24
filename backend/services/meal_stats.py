from typing import Any

from backend.schemas.meals import MealConsumed, MealDailyOut


def aggregate_meals_daily(meals: list[dict[str, Any]]) -> list[MealDailyOut]:
    """Group meal rows by ISO date string, oldest first, omitting empty days."""
    by_day: dict[str, list[dict[str, Any]]] = {}
    for row in meals:
        day_str = str(row["date"])
        by_day.setdefault(day_str, []).append(row)

    result: list[MealDailyOut] = []
    for day_str in sorted(by_day.keys()):
        day_meals = by_day[day_str]
        fiber_values = [float(m["fiber_g"]) for m in day_meals if m.get("fiber_g") is not None]
        fiber_meal_count = len(fiber_values)
        fiber_g = round(sum(fiber_values), 1) if fiber_meal_count > 0 else None
        result.append(
            MealDailyOut(
                date=day_str,
                calories=int(sum(m.get("calories") or 0 for m in day_meals)),
                protein_g=round(sum(float(m.get("protein_g") or 0.0) for m in day_meals), 1),
                carbs_g=round(sum(float(m.get("carbs_g") or 0.0) for m in day_meals), 1),
                fat_g=round(sum(float(m.get("fat_g") or 0.0) for m in day_meals), 1),
                fiber_g=fiber_g,
                meal_count=len(day_meals),
                fiber_meal_count=fiber_meal_count,
            )
        )
    return result


def summarize_meals_day(meals: list[dict[str, Any]]) -> MealConsumed:
    """Compute day summary totals including meal_count and fiber_meal_count."""
    fiber_values = [float(m["fiber_g"]) for m in meals if m.get("fiber_g") is not None]
    return MealConsumed(
        calories=int(sum(m.get("calories") or 0 for m in meals)),
        protein_g=round(sum(float(m.get("protein_g") or 0.0) for m in meals), 1),
        carbs_g=round(sum(float(m.get("carbs_g") or 0.0) for m in meals), 1),
        fat_g=round(sum(float(m.get("fat_g") or 0.0) for m in meals), 1),
        fiber_g=round(sum(fiber_values), 1),
        meal_count=len(meals),
        fiber_meal_count=len(fiber_values),
    )
