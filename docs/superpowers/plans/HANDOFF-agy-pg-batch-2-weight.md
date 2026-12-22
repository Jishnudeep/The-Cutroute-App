# Step 2, batch 2: the Progress screen, the Weight view and the log-weight sheet

Read `HANDOFF-agy-progress.md` first. Commit message: `feat: Progress screen with the weight view and log-weight sheet`

Sketch: `.impeccable/mocks/progress/progress-weight` (`.png` and `.html`). The server contract is in `HANDOFF-agy-pg-batch-1-server.md`, section 1.

## 1. The screen

- New route `/progress`, `screens/progress_screen.dart`, wrapped in `OrangeThemeScope`. Title "Progress" (a heading). **No bottom bar yet** and do not touch `KineticBottomNav`, the router redirect or AI Reviews: that is batch 5.
- Under the title, a Material `SegmentedButton`: Weight, Food, Workouts, Lifts. Selected segment as in the sketch. Labels are never cut off or broken inside a word; if the four do not fit (360 wide, large text), use a horizontally scrollable or wrapping control that keeps 48 dp targets and selected state for screen readers.
- Each view is its own widget in its own file. A view is built and fetches only when first opened, keeps its scroll position and chips when you switch away and back, and loads and fails on its own.
- Food, Workouts and Lifts are placeholders in this batch: one card saying "Coming next." Batches 3 and 4 replace them.

## 2. Data (`lib/features/weight/`)

- `weight_models.dart` (parses the trend contract; dates with `parseWireDate`), `weight_repository.dart` (`getTrend()`, `logWeight(weightKg, date)` to `GET /api/weight/trend` and `POST /api/weight`), `weight_providers.dart` (trend provider, `retry: (_, _) => null`, an injectable clock), `weight_logic.dart` (all wording and range filtering).
- Add the providers to `user_state_reset.dart`, with a two-user test.
- Teach `FakeBackend` both endpoints (stored per user, a POST for an existing date replaces it and the next trend includes it).

## 3. Weight view, top to bottom

1. Range chips: **30 days**, **90 days** (default), **All**. They filter the chart only, from data already loaded.
2. **Orange block:** the trend weight large ("82.7 kg"). Under it: "trend weight, down 0.5 kg a week" / "up 0.3 kg a week" / "trend weight, holding steady" (under 0.05 either way) / just "trend weight" with no rate. Then a divider and up to three figures: latest weigh-in ("82.4 kg" / "today", or "yesterday", or "on 18 Dec"); "4.7 kg" / "to target" (when reached: "Reached" / "target 78 kg"; omitted with no target); "Feb 2027" / "at this pace" (only with a projected date).
3. When there is no projected date, one line under the orange block says why, from `projection.reason`:
   `need_weigh_ins`: "2 more weigh-ins to project a date" (singular too) · `need_days`: "3 more days of weigh-ins to project a date" · `not_heading`: "No date while the trend isn't moving toward your target" · `too_far`: "At this pace your target is more than 2 years away" · `no_target`: "Add a target weight to see a date" with a button that opens `/profile/details` · `stale`: "Your last weigh-in was 3 weeks ago. Weigh in to update your trend" · `reached`: no line (the block says it).
4. **Card "Weight trend"**, subtitle "Dots are weigh-ins, the line smooths out daily swings". A new chart in `metric_charts.dart`: grey dots for weigh-ins, the orange trend line, a bigger dot and value label on the latest trend point, a dashed target line labelled "Target 78 kg". **The x axis is real time**: a week without weigh-ins takes a week of width. Three date labels. Include the target in the y range when it is within 8 kg of the plotted values; otherwise leave the line out and add "Target 60 kg is off this chart." A range with no weigh-ins says "No weigh-ins in the last 30 days." Screen reader text: range, number of weigh-ins, first and latest trend, weekly rate, target.
5. **Card "Trend change over":** one row per entry in `changes`: "7 days" / "−0.5 kg" (use "−", U+2212, and "+"; zero is "0.0 kg"). With no entries: "Changes show after a week of weigh-ins."
6. **Card "Your numbers"** (in the brief, not in the sketch; same row style): "7-day average"; "Weekly rate, last 14 days"; "Against your plan" with "On pace", "Ahead of plan" or "Behind plan" and a second line "Plan: down 0.5 kg a week". Leave out any row whose value is null, and the card when all are. No red, no icons that judge.
7. **Card "Weigh-ins":** newest first, date ("Tue 22 Dec", with the year when it is not this year) and weight. Show 10, then a "Show all 84" button (and "Show fewer").
- A cream **"Log weight"** floating button at the bottom right, as in the sketch. The list scrolls far enough that it never covers the last row, and it never covers content at large text.
- **Empty state** (no weigh-ins): no chips, block or charts. A card "No weigh-ins yet" / "Log your weight to see your trend." with a "Log weight" button (no floating button then).
- Loading: skeleton cards. Error: `ErrorBanner` with Try again. Pull to refresh.

## 4. Log-weight sheet

`showOrangeModalBottomSheet`, scroll-controlled, safe with the keyboard open and at 2x text on 360x640.

- Title "Log weight", then "Today, 22 Dec".
- `NumberStepper` in 0.1 kg steps (tapping the number allows typing), prefilled with the latest weigh-in, else the profile weight. **With neither, no number is invented:** show an empty "Weight in kg" text field instead, with Save disabled until it is valid.
- Limits 35 to 300 kg, with the wording used by profile validation. Values are sent with 1 decimal (no float dust such as 82.60000000001).
- If today already has a weigh-in: "Replaces this morning's 82.6 kg" when it was saved before noon local time, else "Replaces today's 82.6 kg".
- **Save:** `POST /api/weight` with today's date from the clock **at the moment of saving**, then `PUT /api/profiles/me` with only `{"weight_kg": ...}`. Do not call calculate-plan: saving a weight must not change the daily targets.
  - Weigh-in fails: the sheet stays open with the error and the value, Save works again.
  - Weigh-in saved but the profile update fails: close, refresh, and a snack bar "Weigh-in saved. Your profile still shows the old weight."
  - Success: close, refresh the trend and the profile. Say "Weight saved" in a snack bar.
- One request per tap, Save shows progress, and closing the sheet mid-save is safe (the data still refreshes).

## Tests

Real screen, real taps, through `FakeBackend`: every state above (empty, loading, error and retry, stale, each projection reason, no target, reached); the chips; the exact request bodies and that calculate-plan is never called; both save failures; double tap; midnight (open at 23:59, save at 00:01 sends the new date); two users; semantics labels; layout at 390 and 360 wide at 1.0, 1.3 and 2.0; 48 dp targets; chart geometry (gaps take width, the target line sits at the target's y, a dot per weigh-in in range).
