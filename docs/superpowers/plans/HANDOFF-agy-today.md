# Handoff to agy: the Today screen (master brief, step 3)

Read this first, then the batch brief you are given (`HANDOFF-agy-td-batch-N-*.md` in this folder). You write all the code; a director session reviews every diff and sends you back with fixes.

## What we are building

The last new screen of the redesign: Today, the + button and the setting that lets cardio calories count toward the day's budget.

1. Server and migration file.
2. Today: status card, week strip, past days.
3. Today: Next and Logged today.
4. The + sheet, the Profile switch, routing (Today becomes the first tab).
5. A last pass.

## Source of truth

- `docs/superpowers/specs/2026-12-21-today-and-progress-brief.md`: section 3, every "Today" part of section 5, the Today line under Recovery, sections 6 and 8.
- Sketch `.impeccable/mocks/progress/today.png` and `.html` (read the html for exact sizes, spacing and colours).
- Sketch of the + sheet: `D:\Gen AI Projects\CutRoute\.impeccable\mocks\decision\today-v2-log-sheet.png` and `.html`. Read only; never change anything there. Use its layout with the orange look, not its blue colours.
- Where a batch brief and a sketch differ, the batch brief wins.

## Rules

The "Where you work" and "Rules (every batch)" sections of `HANDOFF-agy-progress.md` apply in full, with these changes:

- This step adds exactly one migration file, `backend/migrations/007_cardio_adds_to_budget.sql`. **Write the file only. Never apply it, never run SQL, never use a Supabase tool or CLI.**
- Baseline before batch 1: backend 582 passed; `flutter analyze` 0 issues; `flutter test` 1,080 passed, 0 failed.
- Add your rows to `docs/superpowers/notes/progress.md` under a new heading "Today, step 3".

## Decisions already made

- The "Review my day" row has the title "Review my day" and the second line "AI reviews of today's workout and meals". It opens AI Reviews. It never requests a review by itself.
- The workout slot always shows the next routine, also on rest days, using `pickNextRoutine` (step 1).
- On a past day, Next is hidden and the + sheet leaves out Workout.
- The arrows go back 30 days at most (today and the 29 days before), because cardio can only be logged for those days.
- The weigh-in row follows the sketch: "82.4 kg", then "Trend 82.7, down 0.5 kg a week".
- With the cardio setting on, the day's budget is the calorie target plus that day's cardio kcal. "kcal left of N" shows that budget, with "includes 140 kcal from cardio" under it. Nutrition shows exactly the same numbers. Progress Food does not change.
- A finished workout is any completed session, as the app treats it today. **Do not change** which sessions the calendar or the statistics count, and **do not change** the "Discard workout" button.

## Not in this step

The orange look on Workouts, Nutrition, Cardio, Profile and AI Reviews.
