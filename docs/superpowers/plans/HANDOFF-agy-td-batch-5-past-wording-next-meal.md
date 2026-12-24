# Batch 5: past-day wording and the Next meal slot

Read `HANDOFF-agy-today.md` first. Commit message: `fix: Today past-day wording and Next meal after it is logged`. Write each test first and see it fail.

## 1. A finished day does not say "left"

On a past day the status card's "kcal left of 2,100" reads as if there is still time. For past days only:

| Case | Calories | Protein |
|---|---|---|
| Below the target | "860" / "kcal under your 2,100" | "102 g" / "protein under your 180 g" |
| Above | unchanged "kcal over your 2,100" | the same pattern as calories |
| Exactly on it | "0" / "on target" | "0 g" / "on target" |

Today keeps "left". The screen reader text changes with the visible text. The cardio note, the bars and the carbs and fat lines stay as they are. Compare the numbers as displayed (rounded), so a day never reads "0 under".

## 2. Next does not offer a meal that is already logged

Dinner logged at 7:45 PM and Next still says "Dinner, Add". When a meal of the current time's type is already logged today, the Next meal row is titled Snack and presets Snack, for both Add and the recent chips. Otherwise the meal-type rule is unchanged. While today's meals are loading or failed, keep the time's type. This applies to the Next row only, not to the + sheet or the Nutrition tab.

Tests: dinner logged at 19:00 gives Snack; a meal of another type only keeps Dinner; yesterday's dinner does not count; past midnight the new day is used.

## Final message

The test counts you actually got (full `flutter test`), the commit hash, and anything you noticed and did not fix.
