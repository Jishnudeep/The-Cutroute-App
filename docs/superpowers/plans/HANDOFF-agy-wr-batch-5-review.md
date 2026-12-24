# Batch 5 review: one test that guards nothing

Test-only change. The director ran the whole suite (511 backend, 919 Flutter, analyze clean) and broke rules by hand. With `segments: [text],` in `OrangeHeroNumber` changed to `segments: const [],` the number never shrinks, and every test still passed: `maxLines: 1` with `softWrap: false` cuts the text off without any overflow error, so a one-line check cannot see it.

Make the "12,480 kg" tests in `test/layout/lifts_and_past_workout_layout_test.dart` (past workout and lift detail, 360x640 at 2.0) also check that the whole number is drawn: its unwrapped text width fits the width it was given. Make the same check for the longest word in the headline test ("Train hamstrings and shoulders") if it does not already have it. Show that the number test fails with the line changed, then restore the line. Do not change production code. One commit: `test: big numbers are never cut off`. Run `flutter analyze` and that test file.
