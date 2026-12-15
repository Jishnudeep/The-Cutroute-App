# Batch 5: 360 px and 200% text layout, 48 dp touch targets (review findings H11, H12)

Read `HANDOFF-agy-ux-fixes.md` first. Commit message: `fix: layouts hold at 360 px and 200% text, touch targets at least 48 dp`

## The problem

At 200% system text, on a 360 px wide phone (seen in a browser build of the real code):
- the welcome headline breaks mid-word ("Your jo / urney");
- on the workout screen the weight and reps steppers fall below the fold, so each set needs a scroll before the pinned "Log set" (the top area is too tall);
- the finish sheet ("End Workout?") clips its buttons and is not scrollable, so "Discard" is pushed off screen;
- the routine preview sheet is not scrollable: with six or more exercises or large text, "Start workout" can be pushed off;
- `Row`s with no flexible child overflow: "My Routines" + "Add", the calendar header, recovery rows (some at 100%), the rest bar;
- headlines built with `RichText` ignore the system font size entirely (sign-in/sign-up footer links, the feedback headline "How hard did that feel?", the recovery headline; grep `RichText` in `cutroute-ui/lib`);
- `FittedBox(fit: BoxFit.scaleDown)` makes the main numbers smaller when text is made bigger (stepper number in `core/widgets/number_stepper.dart`).

Touch targets under 48 dp on the one-handed path:

| Control | Size now |
|---|---|
| Exercise number chips (active workout strip) | 40 x 40 |
| Rest "-15s" / "+15s" / skip | visible 28 to 36 tall, hit areas overlap |
| Rating ladder columns (workout_feedback_screen) | about 30 wide at 360 px, and the hint says "drag or tap" but there is no drag |
| Routine editor number fields (sets, reps, weight) | about 66 x 38 |
| Routine editor drag handle and delete | 24 and about 40 |
| "Sign In" / "Sign Up" footer links | about 22 tall, no button role |
| Recovery back button and tabs | 44, about 35 |

(The Anatomy body-map hit areas on the recovery screen are 9 to 25 dp: the review keeps the Breakdown tab as the default; make sure Breakdown is the default tab and list the body map under "Noticed, not fixed" unless you can enlarge it safely.)

## Acceptance

### A. A reusable layout test harness (write this first)
1. `test/test_utils/layout_harness.dart`: a helper `pumpAtScale(tester, widget, {double width = 360, double height = 640, double textScale = 1.0})` that sets the surface size, device pixel ratio 1, and a `MediaQuery` text scaler, wrapped in the app theme and a `ProviderScope` with overrides. Plus an `expectNoOverflow(tester)` that fails when `tester.takeException()` is a `FlutterError` about overflow (RenderFlex overflowed). And `expectMinTapTarget(tester, finder, 48)` that checks the finder's rendered size (`tester.getSize`) is >= 48 in both directions (for widgets with an invisible bigger hit area, measure the tappable area: the `InkWell`/`GestureDetector`/`IconButton` render size, not the painted child).
2. Layout tests, one per screen, each of which must FAIL on the old code and pass after: welcome, sign-in, sign-up, workouts home (empty and with 8 routines), routine preview sheet (8 exercises), routine editor (with 6 exercises), active workout (checks the Log set button, both steppers and the exercise title are all visible without scrolling at 360 x 640 at 130% text; at 200% the Log set button stays pinned and visible and the steppers are reachable by one scroll at most; document which you measured), finish sheet, rating screen, recovery screen. Test at 360 x 640 with text scale 1.0, 1.3 and 2.0. No overflow exceptions at any of them.
3. Tests that no "mid-word" break happens: for the welcome headline find the `RenderParagraph` at 2.0 scale and assert it has no line that ends in the middle of a word (compare the laid-out lines against the word list, for example with `getBoxesForSelection`/`TextPainter.computeLineMetrics`), or reduce the headline size/`softWrap` so words wrap whole. Pick the simplest check that fails on the old code.

### B. Layout fixes
4. Bottom sheets (routine preview, finish, exercise picker): `isScrollControlled: true`, content in a `SingleChildScrollView` (or `DraggableScrollableSheet`) with `SafeArea`, the primary button pinned at the bottom outside the scrolling part where practical, max height 90% of the screen.
5. Header rows (`My Routines` + `Add`, calendar header, recovery rows, rest bar): give text `Expanded`/`Flexible` and let the secondary control wrap below on small widths (`Wrap`) rather than overflow.
6. Replace every `RichText` with `Text.rich` (it follows the system text size). Remove `FittedBox` scale-down from the stepper number and anywhere else on the real (non-sample) screens, replacing it with a layout that wraps or gives the number enough room; the number must get bigger, not smaller, at 200%.
7. Active workout screen: reduce the vertical chrome above the steppers so that the steppers and Log set fit at 360 x 640 at 130% text without scrolling. Do not redesign the screen (see master rules). Typical savings: collapse the "Last time" pill to one short line ("Last time: 3 x 8 at 62.5 kg"; this is review P6, in scope only because it sits here), tighter paddings, a smaller title scale step. Keep the 48 dp steppers and the 56 dp Log set button.
8. Decide a text-scale policy and write it in a comment in `main.dart`: no clamp for body text, `MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 2.0)` at the app level so nothing exceeds 200% (this is what the tests exercise). Test that it is applied.

### C. Touch targets
9. Every control in the table above reaches at least 48 x 48 dp (visible size may stay smaller if the hit area is 48; measure the hit area). For the rating ladder use one gesture area over the whole ladder: tap or horizontal drag selects the level under the finger (`GestureDetector` with `onHorizontalDragUpdate` mapping x to a level, and `onTapDown`); the visible columns can stay compact but the touch row is >= 48 tall. Test tap and drag select the right level.
10. The sign-in and sign-up footer links become real `TextButton`s (48 dp, button role, follow text size).
11. Routine editor: number fields at least 48 tall with a visible label that is not clipped at 200%; drag handle and delete buttons 48 dp with tooltips ("Reorder", "Remove exercise").
12. Recovery: back button and tabs 48 dp; Breakdown tab default.
13. Add `expectMinTapTarget` tests for each item (exercise chips, rest buttons, ladder, editor fields, handle, delete, footer links, recovery back and tabs).

## Out of scope
Semantics labels for screen readers beyond what you add on the controls you touch (later batch), the sample screens, colour changes (batch 4).

## Done when
`flutter analyze` 0 issues, `flutter test` green, one commit with the message above. List each layout test with the sizes and scales it covers, and say which assertions you saw fail on the old code.
