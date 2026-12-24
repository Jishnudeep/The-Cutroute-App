# Batch 3 review fixes

Read `HANDOFF-agy-progress.md` first. Commit message: `fix: chart dates at large text and across years, first-day food card`. Its own commit, before batch 4. Do these five and nothing else.

The view matches the sketch: 1,013 tests and analyze pass here, and 10 of 12 deliberate breaks were caught. Write each test first and see it fail.

1. **Chart dates are cut off at large text.** At 360 wide, 2.0 text, the x axis of the Food charts reads "24 …", "7 D…", "21 …". A date is never truncated: show fewer labels (first and last) or stack them when three do not fit. This is in the shared date row, so it applies to every chart that uses it (weight, food, lifts). Test that no date label exceeds its lines at 360 wide, 2.0, with a font wide enough to be realistic (say which you used).
2. **Long ranges need the year.** The "1 year" food charts read "29 Dec", "22 Jun", "21 Dec", which looks like it runs backwards. When a chart's first and last dates are 300 days or more apart, label with month and year ("Dec 2025", "Jun 2026", "Dec 2026"). Same for the weight chart's "All". Shorter ranges keep "24 Nov".
3. **The first day looks broken.** A user whose only meals are today's sees "Log a meal to see your averages", as if nothing was saved. In that case (meals today, none on an earlier day in the window) the card says "Your averages start tomorrow", with "Today isn't finished, so it isn't counted yet." under it and the same button. With no meals at all it stays as it is.
4. **Untested: a deleted meal.** Removing the `dailyMealsProvider` reload after deleting a meal leaves every test green. Test through the controller that deleting a meal makes the next Food fetch happen and drops the meal.
5. **Untested: a target above every bar.** Leaving `targetValue` out of the bar chart's y scale leaves every test green. Test that with all bars well under the target, the axis still reaches it.

For 4 and 5, make the break, watch the new test go red, and restore. Run `flutter analyze` and the full `flutter test` suite after your last edit and report the counts.
