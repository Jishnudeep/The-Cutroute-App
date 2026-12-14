# Batch 2: the Nutrition tab (manual entry)

Read `HANDOFF-agy-nutrition-cardio.md` first, and the batch 1 routers and schemas (`backend/routers/meals.py`, `backend/schemas/meals.py`): the app is built to that contract. Commit message: `feat: Nutrition tab with meals, daily totals, add again and recents`

No backend changes. If the contract does not fit, STOP and say so.

## Pieces

- `lib/features/nutrition/`: models (`Meal`, `MealType`, `MealSource`, `MealLimits`, `MealDraft`, `DailySummary`), `meal_repository.dart`, validation, the pure functions below, providers. Closed lists and limits copy `backend/schemas/common.py` exactly (say so in a comment, as `profile_models.dart` does). An unknown or null meal type from the server must not crash and must not be turned into a different type silently: show it as "Other".
- `lib/screens/nutrition_tracking_screen.dart`: replace the sample screen completely. `lib/screens/meal_form_screen.dart`: new, used for add, edit and add again, opened with `push` so back returns to the tab.
- `app_router.dart`: `/nutrition` opens the new screen. Opening the form route without its arguments (Android can restore a route without them) must not crash: go to `/nutrition`.
- `lib/core/models/models.dart`: remove the old `Meal`, `MealType` and `MockData.todayMeals` once nothing uses them. Leave everything AI Reviews and the old Cardio sample use.
- `test/screens/coming_soon_screen_test.dart`: Nutrition is no longer a Coming soon page; keep the Cardio and AI Reviews cases.

## The day view

1. App bar title "Nutrition". A day row: previous day, the day's name ("Today", "Yesterday", else "Tuesday 8 December", with the year when it is not this year), next day. Tapping the name opens a date picker (no future days). Next is disabled on today. If the app stays open past midnight, "today" must be worked out again, not kept from launch (inject the clock so tests can move it).
2. **Totals card**, from `GET /api/meals/summary`:
   - With a calorie target: the main number is what is left ("640 kcal left"), with "1,360 of 2,000 kcal eaten" under it. Over target: "120 kcal over". No scolding words, no red for over.
   - Without a calorie target (Tracking only): the main number is what was eaten ("1,360 kcal eaten"); no "left", no percentage, no bar, no made-up target.
   - Protein, carbs, fat: eaten and, only if that target exists, "of N g" with a bar that shows the true share (full at 100 percent or more). Each target is judged on its own. Zero targets must not divide by zero.
   - Keep the old look (big number, three macro cards, sage) without invented values. At large text the three macro cards stack.
3. **Meals**, from `GET /api/meals?date=`: grouped by meal type in the order breakfast, lunch, snack, dinner, beverage ("Drinks" as the heading, "Drink" in the form), only groups that have meals. A row: name, "420 kcal", "24 g protein, 32 g carbs, 18 g fat" (leave out a missing macro). A meal with source photo or text carries a small "Estimate" label.
   Tapping the row opens edit. A labelled 48 dp menu button on the row offers "Edit", "Add again" and "Delete".
4. Delete asks with `confirmDestructive` ("Delete <name>?"), shows an error and keeps the row when it fails, and updates the totals when it works. If the server says 404 the meal is already gone: refresh and show no error.
5. Empty day: today "Nothing logged yet today. Add your first meal.", another day "Nothing logged on this day." plus the add button.
6. One obvious "Add meal" button in the lower part of the screen that does not cover the last row or the bottom bar.
7. Meals and totals load together with one spinner the first time; a failure shows `ErrorBanner` with Try again. When only refreshing after a save, keep the old content on screen. Changing day quickly must never show one day's meals under another day's name (a slow answer for the old day arriving late). Pull to refresh works.

## The meal form

8. Title says what happens and where it goes: "Add meal" / "Edit meal", and a line "For Today" / "For Monday 7 December". Meal type as five choice tiles or chips (48 dp, selected state read out, not colour only). For a new meal the suggested type follows the clock (before 11:00 breakfast, 11:00 to 15:59 lunch, 16:00 to 17:59 snack, from 18:00 dinner).
9. Fields: "What did you eat?" (1 to 100 characters), Calories (whole number 0 to 5,000), Protein, Carbs, Fat (0 to 1,000 g, comma or dot decimal), "Fiber (optional)". Fiber empty is sent as null. All others are required. Messages sit under the field, in plain words ("Enter calories from 0 to 5,000."), appear after the person leaves the field or tries to save, and clear while fixing. Number keyboards, Next moves to the next field, the Save button stays reachable with the keyboard open.
10. Save sends one request even when tapped twice, shows a spinner, and on failure shows `ErrorBanner` with Try again and keeps everything typed. On success it returns to the day view, which shows the meal and new totals.
11. **Idempotent create**: the form makes one UUID when it opens (`generateUuidV4`; move it to a shared place such as `lib/core/utils/` if nutrition would otherwise import workouts) and sends it as `id` on every try. Trap: if the first try reached the server but the answer was lost, and the person then changes a number and taps Save again, the server answers 200 with the OLD row. So after a create, compare the returned meal with what was sent; if it differs, send the sent values with `PUT /api/meals/{id}`. Test exactly this story.
    The database keeps one decimal for grams (`numeric(5,1)`) and the server trims names, so the app rounds grams to one decimal and trims the name BEFORE sending and comparing; otherwise every "20.16" looks like a lost answer. Make `FakeBackend` round and trim the same way.
12. Edit sends a partial update with the changed fields only; nothing changed means no request. Clearing fiber sends `fiber_g: null`. `source` is never sent on edit. A 404 on edit says "This meal was deleted." and returns to the day view refreshed.
13. Leaving with unsaved changes asks "Discard changes?" (Keep editing / Discard), using the same pattern as the routine editor. No question when nothing changed.
14. **Advisory hint** (pure function in `lib/features/nutrition/`, unit tested): calories implied by macros = 4 x protein + 4 x carbs + 9 x fat. When calories and all three macros are valid, and the gap is at least 15 percent of the entered calories AND at least 25 kcal, show "These amounts add up to about 640 kcal. You entered 400. Worth a quick check." It never blocks saving, is not styled as an error, and is announced politely. Entered calories of 0 with macros worth 25 kcal or more also shows it.

## Add again and recents

15. "Add again" on a meal row opens the form filled with that meal (same type, numbers and name), for **today** whatever day is on screen, with source `repeat` and a new id. One more tap on Save logs it. After saving, the day view shows today.
16. On the add form, when the name is still empty, show "Recent meals" (up to 5, from `GET /api/meals/recent`): tapping one fills the form with source `repeat` and keeps the day chosen for this form. If recents fail to load or there are none, leave the section out; the form must not be blocked or show an error for it.
17. `source` is `manual` for typed meals.

## Sign-out

18. Every new user-scoped provider (selected day too) is reset in `user_state_reset.dart`. Two-user test with `FakeBackend`: A logs a meal and looks at another day, signs out, B signs in and sees today and none of A's meals.

## Tests

Teach `FakeBackend` the meals endpoints with real behaviour (per user, per day, idempotent on id, 404s, summary computed from the stored meals). Flow tests through the real router and screens in `test/flows/nutrition_flow_test.dart`; pure functions in `test/features/nutrition/`; layout at 360x640 and 1.0, 1.3, 2.0 for the day view (with target, without, empty, with long names) and the form (empty, all errors showing, with the hint) in `test/layout/nutrition_layout_test.dart`; semantics (field names, icon buttons with tooltips, selected type) added to `test/a11y/semantics_test.dart`.

Must include: the late answer for the old day (7), the lost-answer story (11), double tap on Save, past midnight (1), every limit message, tracking only with no "left", over target, one target missing, 360 px with the keyboard open.

## Out of scope

Photo and text estimate (batch 3), the Home tab, plan calculation.
