# Batch 4 review: fix these before batch 5

Read `HANDOFF-agy-fixes-and-reviews.md` first. The director read the whole batch 4 diff and broke seven rules by hand; the tests caught all of them. Good work. The points below are mostly about correct reviews being thrown away. Each needs a test that fails before the fix. Commit message: `fix: batch 4 review fixes`

1. **Ordinary true sentences fail the number check.** "You logged 3 meals", "you did 4 exercises", "effort 7 out of 10" and "in the last 7 days" all use numbers that are not in the snapshot today, and one of them in the summary turns the whole review into a 503. Put the facts in the snapshot:
   - `daily_meal`: `totals.meals`.
   - `daily_workout`: `totals.exercises` (different exercises that day) and, when there was cardio, `totals.cardio_sessions` and `totals.cardio_minutes`. A session gets `totals.exercises` too.
   - wherever an effort rating is sent: `effort_scale_max: 10` once at the top level (workout and weekly).
   - `weekly`: `window_days: 7`; next to `days_with_entries` a `days_without_entries` with the same keys except `any`; and how the average of the days with meals compares with the calorie and protein targets, when set, in the same `target`/`left`/`over` shape as `daily_meal` (reuse `_target_diff` with the rounded average).
   Update the whole-object tests, and add a test per type with a realistic friendly answer that uses these sentences and passes untouched.

2. **One unknown number should not cost the person the whole review.** This replaces "a summary with one makes the whole answer unusable" in the batch 4 brief. Split the summary into sentences (after `.`, `!` or `?` followed by a space; "62.5 kg" must stay whole), drop each sentence with an unknown number and count it as dropped. If no sentence is left, then 503 as before. Nothing with an unknown number may ever be returned or stored. Tests: one bad sentence of three; a decimal in the middle of a sentence; every sentence bad gives 503 and the old review stays.

3. **The "last time" lookup will go wrong for regular users.** The database API returns at most 1,000 rows per request, and these two reads have no order: all sessions up to the date, and all sets ever logged for today's exercises. After some months the rows that come back are arbitrary: "last time" may be a session from long ago, and even today's session may be missing. Read today's sessions on their own (`local_date` = date). Read history newest first with an explicit limit (a named constant, 1000, with a comment), completed sessions by `local_date` then `start_time`, and sets by `logged_at`, both limited to on or before the day. Make the fake database cap every select at 1,000 rows (so this class of bug shows up), check that no other test depends on more, and add a test with more than 1,000 older sets inserted before the newest one.

4. **Say in the comment of `find_unknown_numbers`** that number words above twelve and the word "one" are not checked either.
