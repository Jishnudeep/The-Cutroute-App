# Batch 5: whole-branch pass

Read `HANDOFF-agy-nutrition-cardio.md` first. Commit message: `test: Nutrition and Cardio contract, layout and accessibility pass`

1. Read `git diff 205d748..HEAD` as a stranger. Fix real bugs you find, each with a failing test first; list doubtful ones instead of fixing them.
2. **Contract test**: closed lists and limits are written twice (Python and Dart). Add one Dart test that reads `../backend/schemas/common.py` as text and checks that meal types, meal sources, cardio types, intensities and every nutrition, steps and cardio limit match the Dart constants. It must fail when either side changes.
3. Every new screen, sheet and dialog (day view, meal form with estimate block, photo notice, meal menu, cardio tab, session form, steps sheet) at 360x640 and text scale 1.0, 1.3, 2.0: no overflow, primary action reachable, targets at least 48 dp, with long names and the largest allowed numbers (5,000 kcal, 1,000 g, 100,000 steps, 600 min). Add only the missing cases.
4. Accessibility sweep in `test/a11y/semantics_test.dart` over the new screens: no `IconButton` without a tooltip, every field named, live regions on errors. Contrast of every new text and background pair in `test/core/theme/palette_contrast_test.dart` or `theme_contrast_test.dart`.
5. Search the new code for: leftover mock data, unused code, `TODO`, `print(`, hard-coded colours, text under 12 sp, copied helpers that should be shared, stale comments that mention the old sample screens.
6. README and `backend/.env.example`: the README must not promise what does not exist, and must mention the new settings and that the owner adds `GEMINI_API_KEY` to `backend/.env`. Only lines this work makes wrong.
7. Run everything, record counts, progress row.
