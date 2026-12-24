# Batch 1 review fixes

Read `HANDOFF-agy-progress.md` first. Commit message: `test: cover the 7-day edge and old lifts, drop an unused helper`. Its own commit, before batch 2.

The server batch is good: 574 passed here, and 22 of 24 deliberate rule breaks were caught. Two were not:

1. Changing `last_7_start = today - timedelta(days=6)` to `days=7` in `compute_workout_stats` leaves every test green. Add a test with a session exactly 6 days before today (counted in `last_7_days` and `sets_7d`) and one exactly 7 days before (not counted in either).
2. In `build_lifts_list`, returning `all_points[0]` instead of `all_points[-1]` for an exercise last done more than 400 days ago leaves every test green. Add a test with two or more such old sessions that checks the one point is the newest.

Check each new test goes red with that change, then restore the code.

3. `fetch_all_rows_by_ids` and `IN_FILTER_BATCH_SIZE` are used by nothing but their own test. Remove them, their test and the re-export (the brief asked for the helper, but nothing turned out to need it).

Run the backend tests and report the count.
