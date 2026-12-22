# Step 2, batch 5: the tab bar, AI Reviews, fiber and the step goal

Read `HANDOFF-agy-progress.md` first. Commit message: `feat: Progress tab, AI Reviews as its own screen, fiber line and step goal`

## 1. Tab bar

- `KineticBottomNav`: the fifth tab becomes **Progress** (route `/progress`, a chart icon from `Icons`), replacing AI Reviews. The other four tabs keep their names, icons and order. Raise the labels to 12 sp and check the bar at 360 wide at 2.0 text (nothing clipped or overlapping; if the system scale cannot fit five labels, cap the bar's text scale and keep tooltips and screen reader labels).
- On the Progress screen the bar uses the orange tokens (sketches), everywhere else it looks as before apart from the label size.
- The Progress screen shows the bar. The Log weight button sits above it.

## 2. AI Reviews

- `/ai-reviews` stays, but it is now a pushed screen: no bottom bar, a Back button. Back from it (button or system) returns to where it was opened from; with nothing under it (deep link), Back goes to `/progress`. The review detail screen still returns to AI Reviews.
- Reached from: an "AI reviews" action in Progress's app bar (every view; an icon button with that tooltip, or text if it fits), and a "Review my week" button on the Weight view (also in its empty state), below the orange block or the history, clearly visible without scrolling far. Both push; neither asks for a review by itself. The Gemini notice and the request flow stay exactly as they are.
- Show how many are left **before** the user asks: "7 of 10 left today" under the intro line, from `GET /api/reviews/quota`. Refresh it after every request (success or failure), on resume and at midnight. At 0: "No reviews left today. You can ask for more tomorrow." and the request rows that would make a new review are disabled (rows with today's review ready still open). If the quota call fails, show nothing and leave the rows enabled.
- The list shows the last **30** days (heading "Last 30 days").
- Keep redo and the daily limit as they are.
- Search the app for anything that still assumes AI Reviews is a tab (router redirects, `currentIndex: 4`, "go('/ai-reviews')", copy, tests, README) and fix it.

## 3. Fiber in Nutrition

Under the day's macros: "Fiber 18 g, from 3 of 4 meals" (singular too: "from 1 of 1 meal"), from `consumed.fiber_g`, `fiber_meal_count` and `meal_count` in the meal summary. Hidden when `fiber_meal_count` is 0 or the fields are missing. Current Nutrition styling. Nothing else on that screen changes.

## 4. Step goal

- Profile screen, inside the "Daily targets" card: a row "Step goal" with "10,000 steps" (or "No step goal") and an edit button. Editing opens a small dialog: whole number 1 to 100,000, the same parsing as step entry, Save and Cancel, and "Remove goal" (sends `null`). Saving sends only `step_goal`, never calls calculate-plan and leaves the targets alone. Errors keep the dialog open with the value.
- The row is there even when there are no daily targets yet.
- The steps chart in Progress shows the new goal when opened again.

## Tests

Real router and real taps: all five tabs; Progress selected; AI Reviews from both entry points and Back from each; deep-link Back; the detail screen's Back; quota wording including 1 and 0 left, failure, and refresh after a request; 30 days; fiber shown, singular and hidden; step goal save, remove, invalid, failure, and the chart updating; two users; semantics; layout at 360 wide up to 2.0; 48 dp targets.

## 5. Learned from the earlier reviews

- A route pushed on top of another leaves it alive. When it returns, reload what it may have changed.
- Text in a small fixed space (tab labels, chips, grid cells) stays on its line at 360 wide, 2.0 text. Check with a realistic font, not Ahem.
- The step goal line on the steps chart already has its legend entry ("goal 10,000"). Do not add a label inside the plot.
- Before committing, break each new rule yourself and see a test go red, including: the bar's selected tab, the Back fallback to `/progress`, the quota refresh after a failed request, fiber hidden at 0, the two-user reset of the quota.
