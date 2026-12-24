# Restyle batch 1: theme, shared widgets, and the Workouts, Nutrition and Cardio tabs

Read `HANDOFF-agy-restyle.md` first. Two commits:

1. `feat: orange theme app-wide and on the shared widgets`
2. `feat: orange look on the Workouts, Nutrition and Cardio tabs`

## 1. Theme

- `main.dart` uses `OrangeTheme.data`. Delete `core/theme/theme.dart` (`AppTheme`), and replace
  `AppTheme.darkTheme` in tests and test utilities with `OrangeTheme.data`.
- `OrangeTheme.data` must cover what `AppTheme` covered, in orange tokens:
  - `inputDecorationTheme`: filled `raised`, radius 12, enabled border `outline`, focused border
    `accent` width 2, error borders `error`, content padding 16. This is what the weight and steps
    sheets already set by hand, so they must look unchanged.
  - `popupMenuTheme` (card color), `floatingActionButtonTheme`, progress indicators and date
    picker readable in orange.
  - A default `FilledButton` is the orange filled button: `accent` fill, `onAccent` label,
    stadium shape, at least 48 dp high.
- `theme_contrast_test.dart` must still check the same things (hint, label, floating label,
  helper and border contrast, the real fields on feedback, goal and routine editor screens),
  now against the orange theme and orange backgrounds.

## 2. Shared widgets (orange only, no switch for the old look)

- `KineticCard`: `card` fill, radius 16, no shadows. Remove parameters nothing uses.
- `KineticButton`: primary is the filled orange stadium button. `secondary` is outlined
  (`outline` border, `text` label). Remove the `cardio` and `nutrition` variants and update the
  callers. Keep loading, disabled and semantics behavior.
- `KineticInput`: label above in the orange text styles (accent while focused), field from the
  theme, no glow. Keep every behavior.
- `ErrorBanner`: orange styles.
- `confirmDestructive`, `KineticBottomNav`, `NumberStepper`, `showStepsSheet`/`StepsSheet`, the
  workout overview sheet, the workout day picker and `showUnfinishedWorkoutDialog`: keep only the
  orange look. Remove their `orangeStyle`, `orangeTheme`, `useOrangeTheme` and `isOrange`
  switches and update all callers.

## 3. The three tabs

All three: default app bar (no grey bar, title in the theme's title style), screen background
from the theme, side padding 20 as on Today, pull-to-refresh and spinners in the accent. Bottom
sheets open with `showOrangeModalBottomSheet`, dialogs are orange.

**Workouts** (`workouts_routines_screen.dart`, `calendar_strip.dart`)
- A workout in progress that can be resumed is the one orange block (like Recovery's lead card):
  `onAccent` text, title in the display font, still tappable, same content.
- If it cannot be resumed (routines failed to load, or the routine was deleted), it is a normal
  card with the red message, so the message stays readable.
- `Discard` stays red, outside the card.
- Calendar, Recovery shortcut and routine rows are cards. Accent for icons and for marking today
  and workout days; a workout day must still be told apart without color.
- "No routines yet" keeps its layout with the filled orange button. Only one filled orange button
  is visible at a time.
- The routine preview sheet is orange.
- `'${n} Exercises'` becomes `pluralize(n, 'exercise')`. Title Case labels become sentence case.
- Remove `extendBody: true` if the opaque tab bar makes it pointless.

**Nutrition** (`nutrition_tracking_screen.dart`)
- The calories card is the orange block: the main line large in the display font (use
  `OrangeHeroNumber` or `OrangeWordFitHeadline` so it never clips), the other lines `onAccent`.
  Over budget looks the same, only the words differ.
- The three macro tiles are cards with accent bars on a neutral track.
- Meal rows are cards. "Estimate" is a neutral badge like Today's. The meal's kcal is in the
  normal text color.
- `Add meal` is the filled orange button. Day navigator without the grey bar.

**Cardio** (`cardio_tracking_screen.dart`)
- No orange block. Steps, last 7 days and sessions are cards. Today's row in the week list stays
  marked by more than color. Bars in the accent.
- `Log a session` is the filled orange button; `Change` / `Add steps` is outlined.

## 4. Tests

- New `test/flows/orange_look_test.dart`: pump each of the three tabs with data, empty, and with
  its sheet or dialog open where there is one. Walk the rendered tree and fail if any text, icon,
  decoration, border, progress bar or material uses a color from the old palette in
  `AppColors` (other than `error`, `errorContainer`, `onError`), or any text uses Manrope.
  Also check that the theme of a screen under `CutRouteApp` is the orange one. Write it so later
  batches can add screens in one line each. See it fail before you restyle.
- Layout: the three tabs at 360 wide, 1x and 2x text, with long names and large numbers, no
  overflow (extend existing layout tests where there are some).
- Nutrition: an over-budget day shows no red.
- Workouts: the resumable card is the orange block; the unresumable one is not and its message is
  red on a card.

## Final message

Test counts, commit hashes, every small fix you made, and anything you noticed and did not fix.
