# Step 2, batch 3: the Food view

Read `HANDOFF-agy-progress.md` first. Commit message: `feat: food view in Progress`

Sketch: `.impeccable/mocks/progress/progress-food` (`.png` and `.html`). Replaces the Food placeholder. Contract: `GET /api/meals/daily` (batch 1, section 2). Code goes in `lib/features/nutrition/` (or a new `features/food_progress/`), screen widget in its own file, `FakeBackend` learns the endpoint (computed from the meals it stores).

## Data

- One request covers every range: `days` = from the Monday 51 weeks before this week's Monday up to today, so switching chips never refetches.
- Targets come from the profile (`profileProvider`). The weekly weight trend comes from the weight trend provider. If either of those fails, the food numbers and charts still show: leave the trend figure out; for targets, show a short "Couldn't load your targets" line with Try again.
- Meals added, edited or deleted elsewhere must show the next time the view is opened.
- A route pushed on top of Progress leaves this view alive. When `/daily-targets` (or anything else opened from here) returns, reload what it may have changed. Batch 2 missed this for "Add target".

## Rules for every number

- "Last 7 days" means the 7 **full** days before today. Today is left out everywhere in this view (cards, charts and table) because it isn't finished.
- Averages are over logged days only. A day with nothing logged is a gap, never a zero.
- Target comparisons are information, never a warning: no red, no different colour for days over target.

## View, top to bottom

1. Chips: **4 weeks** (default; 28 daily bars ending yesterday), **12 weeks**, **1 year** (one bar per Monday-to-Sunday week: the average of that week's logged days before today; 12 or 52 bars ending with the current week).
2. **Orange block** (always the last 7 full days, whatever the chip): "2,110 kcal" / "a day over the last 7 days, 10 over target" ("under target", or "on target" when the rounded figures match; no comparison without a calorie target). Then "175 g / protein a day", "6 of 7 / days logged", "−0.5 kg / weight trend a week" (omitted without a rate). Nothing logged in those 7 days: "Nothing logged in the last 7 days" and no figures. No targets at all: a "Set your daily targets" button that opens `/daily-targets`, and no dashed lines anywhere.
3. **Card "Calories"** and **card "Protein"**, one chart each: y from 0, bars, gaps where nothing was logged, a dashed target line labelled "Target 2,100" / "Target 180 g". On the 4-week chart the last 7 days are orange (legend "last 7 days", "earlier"); on weekly charts the last full week is orange (legend "last full week", "other weeks"). Calories card footnote: "A gap means nothing was logged. Gaps are left out of averages." Real dates on the x axis (three labels). A range with no data says so instead of drawing an empty chart. Extend `metric_charts.dart` rather than writing a second bar chart; a target above every bar must still be inside the chart.
4. **Card "Daily average, last 7 days":** Protein, Carbs, Fat, each with "target 180 g" under the name when set, then Fiber with "from the 17 of 23 meals with fiber filled in" (singular too). Fiber is averaged over the days that have at least one meal with fiber. No meal with fiber: the Fiber row shows no number and says "No meals had fiber filled in". Card omitted when nothing was logged in the 7 days.

- **Empty state** (no meals at all in the window): a card "Log a meal to see your averages" with a button that goes to Nutrition. No chips or charts.
- Loading: skeletons. Error: `ErrorBanner` with Try again, only this view. Pull to refresh.
- Each chart's screen reader text: what it shows, the range, how many days or weeks were logged, the average, the latest value and the target.

## Tests

Real screen through `FakeBackend`: today excluded; gaps not zeros (a missing day changes neither the average nor shows a bar); averages over logged days; over, under, on target and no targets; weekly grouping across a year boundary; midnight (open at 23:59 and 00:01 with a fixed clock); fiber wording and the no-fiber case; empty; error and retry while the Weight view still works; profile or trend failure; semantics; layout at 390 and 360 wide at 1.0, 1.3, 2.0; chart geometry (bar count, gap positions, target line y, orange bars).
