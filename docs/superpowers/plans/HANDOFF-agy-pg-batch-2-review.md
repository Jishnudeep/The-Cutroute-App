# Batch 2 review fixes

Read `HANDOFF-agy-progress.md` first. Commit message: `fix: segment bar fits on phones, weight view reloads after adding a target`. Its own commit, before batch 3. Do these five and nothing else.

The batch is close to the sketch: 983 tests and analyze pass here, and 9 of 11 deliberate breaks were caught. Write each test first and see it fail.

1. **The segment bar is cut off.** At 390 wide, 1.0 text, the right end of the "Lifts" segment is clipped: the four equal segments need about 357 and there are 350, so it falls into the horizontal scroll. At 360 it is worse. All four segments must be fully visible, with no horizontal scrolling, at 360 and at 390 wide at 1.0 text (less side padding in the segments is enough; keep 14 sp and 48 dp targets). Larger text may still scroll. Test: at both widths the bar's right edge is inside the 20 px screen padding and there is no horizontal scroll view around it. Measure with the real app fonts if the test font gives a false pass or fail, and say which you did.
2. **"Add target" leaves the view stale.** It pushes `/profile/details` on top of Progress; after saving a target and coming back, the trend still says there is none. Reload the trend when that route returns (the plan and target on the server may have changed). Test through the screen: the second trend request happens after popping back, and the new target shows.
3. **"30 days" shows 31 days, "90 days" shows 91.** The ranges are today and the 29 (or 89) days before. Test the edge day on both sides.
4. **Untested: the sheet's starting value.** Making the profile weight win over the latest weigh-in leaves every test green. Test with the two set to different numbers.
5. **Untested: the dots' spacing.** Placing the weigh-in dots by list position instead of by date (the trend line left as it is) leaves every test green. Test that the dots' x values are day offsets, including across a gap.

For 4 and 5, make the break, watch the new test go red, and restore. Run `flutter analyze` and the full `flutter test` suite after your last edit and report the counts.
