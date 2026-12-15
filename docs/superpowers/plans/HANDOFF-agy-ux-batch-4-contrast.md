# Batch 4: readable buttons and hints (review findings H2, H3)

Read `HANDOFF-agy-ux-fixes.md` first. Commit message: `fix: readable button labels and input hints`

Batch 3 already added `test/test_utils/` with a `contrastRatio(Color, Color)` helper and a shared `ErrorBanner`. Reuse them. If the helper is not there, create it (WCAG relative luminance, ratio = (L1+0.05)/(L2+0.05)).

## The problem (measured, see section 5 of the review)

- `KineticButton` (primary and cardio variants) draws a WHITE label on a gradient from `primary A7C8FF` to `primaryContainer 3291FF`: 1.70:1 at the left end, about 2.3 in the middle, 3.17 at the right end. Used by "Get Started", "Sign In", "Sign Up", "Start workout", "Save Routine", "Save & Begin Recovery", "Add New Routine". While loading, the button shows a bare spinner with no label and white-on-light spinner. The button has no button role for a screen reader and no disabled look.
- `inputDecorationTheme.hintStyle` uses `outlineVariant 414753` on the field colour `353534`: 1.32:1. The hint token `AppColors.hint ADB5BD` (5.9:1 on the field) exists and is unused. The rating notes field has no border until tapped; the target-weight field on the goal screen looks like a bare dark box.
- `onGradient 131313` exists (10.9:1 on A7C8FF, 5.9:1 on 3291FF) and is unused.

## Acceptance

1. Tests first (`test/core/widgets/kinetic_button_test.dart`, `test/core/theme/theme_contrast_test.dart`):
   - For `KineticButton` primary and cardio: take the label colour from the rendered `Text`, and the gradient colours from the button's `BoxDecoration`; assert `contrastRatio(label, stop)` >= 4.5 for EVERY gradient stop (and for the midpoint `Color.lerp(first, last, 0.5)`). Fails on old code (1.7).
   - For the theme: `inputDecorationTheme.hintStyle.color` against `inputDecorationTheme.fillColor` >= 4.5. Fails on old code (1.32).
   - A test that renders a `TextField` with a `hintText` inside the real `ThemeData` and reads the effective hint colour, so a change that only fixes the constant but not the theme is caught.
2. Fix the label colour: use `AppColors.onGradient` for the primary and cardio variants. Check the cardio variant gradient (`tertiary FFB4A9` to `tertiaryContainer DE7062`) too, and the secondary variant (label `onSurface` on transparent over `background`, must also be >= 4.5). If a gradient end does not reach 4.5 with the dark label, darken the gradient end rather than the label. The loading spinner uses the label colour. While loading, show the label text next to the spinner (not a bare spinner) so the button keeps its meaning; keep the double-submit protection.
3. Give the button a proper role: wrap in `Semantics(button: true, enabled: !isLoading, label: text)` (merge, so it is read once), make the disabled look visible (lower opacity of the whole button), minimum height 48 dp (keep 56 where it is today).
4. Fix the hint colour in the theme: `hintStyle` uses `AppColors.hint`. Also `labelStyle`/`floatingLabelStyle`/`helperStyle` if they use a low-contrast colour (check each). Give every text field a visible enabled border or a fill that separates it from the card behind it: the field fill must have >= 3:1 against its immediate background, or add a 1 px `outline` (8A919F) enabled border (measure the one you choose and assert it in a test). Check the rating-notes field (`workout_feedback_screen.dart`), the goal target-weight field and the routine editor fields explicitly; fix any that override the theme with a low-contrast style (grep `outlineVariant` and `hintStyle` in `lib/screens`).
5. Search for other places that put text on a low-contrast colour on the SAME screens as the buttons and fields above and fix them if it is a one-line colour change (`white` on gradient chips, `outlineVariant` text such as the RPE numerals and "drag or tap" hint, bottom nav unselected label at 60% alpha = 4.2:1). For each, add the colour pair to a table-driven test `test/core/theme/palette_contrast_test.dart` that lists the pairs the app actually uses with the required ratio (4.5 for text under 18 px bold/24 px, 3.0 for large text and UI borders). Anything you cannot fix in a line goes under "Noticed, not fixed".
6. Do not change the dark tonal palette values themselves (primary, surfaces); only which token a widget uses, plus the gradient end if needed.

## Out of scope
Layout, text scale, touch-target sizes of other widgets (next batch), the sample-data screens' own colours.

## Done when
`flutter analyze` 0 issues, `flutter test` green, one commit with the message above. In your final message include the table of measured ratios before and after (computed by the tests or a script, not estimated).
