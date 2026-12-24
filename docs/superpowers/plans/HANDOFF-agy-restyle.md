# Step 4: the orange look on every screen

You are the builder. The director reviews every batch. Read this file, then the batch brief.

## Goal

Every screen looks like one app: the same colors, fonts, cards, buttons, inputs, sheets, dialogs
and snackbars as Today, Progress and Recovery. At the end nothing the user can see uses the old
blue, green and pink palette or the old fonts (Manrope).

The reference for the look is in the code (`lib/core/theme/orange_theme.dart`,
`lib/features/workouts/workout_orange_widgets.dart`, `lib/screens/today_screen.dart`,
`lib/screens/muscle_recovery_screen.dart`) and in `.impeccable/mocks/built/` (`today*.png`,
`progress-*.png`, `recovery.png`).

## Rules

- This is a restyle. Keep layouts, behavior, wording, navigation and API calls as they are.
- Small fixes are fine where something looks out of place in the new look (spacing, a clipped
  label, a color that carried meaning, a Title Case label). List every one in your final message.
  Anything bigger: say so, do not build it.
- Wording stays. The only allowed text change is casing to sentence case ("My Routines" becomes
  "My routines"). Update test finders to match.
- At most one solid orange block per screen, for the most important thing. Everything else sits
  on cards. A screen with no single headline has no block. One filled orange button per view.
- Protein, carbs and fat have no colors of their own. Text labels, and accent or neutral bars.
  Color is never the only signal.
- Red (`OrangeColors.error`) only for real errors and destructive actions, never for being over
  budget. Red text never sits on the orange block (it is unreadable there).
- Dark only, kg only. 48 dp touch targets, 12 sp minimum, 4.5:1 contrast for text and 3:1 for
  control borders, working at 360 dp wide and at 2x text. Keep every screen reader label, header
  and tap action. A `Semantics(button: true, excludeSemantics: true)` wrapper needs its own
  `onTap`.
- Use `OrangeColors` and `OrangeTypography`. Do not add new colors or fonts. Prefer the theme
  over per-widget styles: if several screens need the same style, put it in `OrangeTheme.data`.
- Never weaken or delete a test to make it pass. A test that asserts an old color or old theme
  may assert the new one instead, with the same strictness. Behavior assertions stay.

## Limits

- No server changes, no new packages, no migrations, no live Supabase or Gemini calls.
- Never open or print `backend/.env`. Never run anything in `backend/scripts/`.
- No push, PR or merge. Never stage the `cutroute-ui/{linux,macos,windows}/flutter/generated_*`
  files. Never use `git stash`.
- Stage files by name. Commit messages end with your own summary line only.
- Append one row per batch to `docs/superpowers/notes/progress.md` under a heading
  `## Restyle, step 4`.

## Checks before you finish a batch

From `cutroute-ui/`: `flutter analyze` (0 issues), `dart format` on the files you touched, and
the full `flutter test`. Report the counts you actually got.
