# Batch 6: units on the number's baseline

In the orange panel of the workout logging screen (`NumberStepper` with `onOrangePanel`, `lib/core/widgets/number_stepper.dart`), "kg" and "reps" sit at about the middle of the big number. In `workout-logging.png` they sit on the same baseline as the number. Fix it, with a test that fails first. One commit: `fix: stepper units sit on the number's baseline`.

- Wherever the unit is beside the number, both share one alphabetic baseline: weight and reps, compact and normal, at every text scale.
- The number never breaks. When the unit does not fit beside it (large text on a narrow screen), the unit goes below, as now. No overflow and no clipped text at 360x640 and 390x844 at 1.0, 1.3 and 2.0, with a long value ("102.5").
- Test the baselines themselves (the drawn baseline of the number against that of the unit), at 390x844 at 1.0 and 1.3 and 360x640 at 1.0, 1.3 and 2.0 wherever the two are side by side.
- The other `NumberStepper` style (used by other screens) does not change.

Run `flutter analyze` and the whole `flutter test` suite. Do not stage the `generated_*` files.
