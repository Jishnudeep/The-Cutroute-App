# Batch 1: server

Read `HANDOFF-agy-workouts-redesign.md` first. Commit message: `feat: one-workout endpoint, routine names and set lists in lift history`

No app code changes in this batch. The app batches rely on the contract below, so keep the field names exactly.

## 0. First: the 8 cardio tests that fail today (its own commit)

`test/flows/cardio_flow_test.dart` sets the app's clock to 14 December 2026, but `FakeBackend` cuts its steps window from the real `DateTime.now()` (around line 740 of `test/test_utils/fake_backend.dart`, also check line 465), so the tests started failing as the real date moved on. Make the fake use the test's clock (`serverTodayOverride`, kept in step when a test moves the clock). Test code only; no assertion changes. Look for the same trap elsewhere in the fake and the flow tests. Commit on its own first: `test: cardio flow tests no longer depend on the real date`.

## 1. `GET /api/workouts/{id}` (new)

One session, for its owner only. 404 "Workout not found" for an unknown id and for another person's (same answer for both). Declare it so that `/active`, `/calendar`, `/history` and `/recovery` still reach their own handlers (test that).

```json
{
  "id": "...", "routine_id": "...|null", "routine_name": "Push Day A|null",
  "start_time": "...", "end_time": "...|null", "status": "completed", "local_date": "2026-12-15",
  "duration_minutes": 62,
  "sets": [ { "exercise_id": "...", "exercise_name": "Bench press", "set_number": 1, "reps": 8, "weight_kg": 80.0, "...": "the rest of SetOut" } ],
  "effort": 8, "effort_label": "Very Hard", "private_note": "...|null",
  "record_exercise_ids": ["..."]
}
```

- `sets` in the order they were logged (`logged_at`, then `set_number`), so exercises appear in the order they were done. Check what rows without `logged_at` do.
- `effort`, `effort_label`, `private_note` come from `workout_feedback` (filtered by `user_id` as well as `session_id`); all null when there is no feedback. The note is never logged.
- `record_exercise_ids`: exercises for which this session's best estimated one-rep max (`estimate_1rm` over its sets) strictly beats the best of every earlier completed session (earlier by `start_time`), **and** at least one earlier completed session with that exercise exists. The first time is not a record. Later sessions do not matter. A session that is not completed has none.
- `routine_name` is null when there is no routine or it was deleted. Never another person's routine name.
- Put the logic in a service, not in the router.

## 2. Routine name on history rows

`GET /api/workouts/history` rows get `routine_name` the same way, with one query for all the routines, not one per row.

## 3. Lift history (`GET /api/exercises/{id}/history`)

- Each point gains `session_id` and `sets`: `[{"set_number": 1, "reps": 8, "weight_kg": 80.0}]` in the order logged.
- `is_pr` no longer marks the very first session. A record is a session that beats all earlier ones on estimated one-rep max, and it needs an earlier one. Fix `mark_prs` and its test.
- Sessions ordered by `start_time`, so two on one day come out in the right order.
- `limit` may be up to 500 (the default stays 20).
- The database returns at most 1000 rows per query and `FakeSupabase` does the same. Today the sets query has no order, so past 1000 sets of one exercise it drops arbitrary ones. Ask for the newest first (`logged_at` descending), and when the cap was hit drop the oldest session from the answer, because it may be only partly there. Test with more than 1000 sets.
- `/previous` has the same unordered query: order it newest first too, so "last time" stays right past 1000 sets. Test.

## 4. Two small things the app needs

- `GET /api/workouts/calendar` currently counts every session, so a discarded workout shows as a trained day. Count completed sessions only. Test with cancelled, in-progress and completed.
- `GET /api/routines` returns routines in no fixed order. Order them by `created_at` (oldest first), so "the next routine" means the same thing every time. Test.

## Tests

Through the HTTP client fixture: the full detail shape; no feedback; no routine and a deleted routine; another person gets 404; a second person's feedback or sets never appear; records (first time none, beaten, equalled, lower, a later better session does not remove an earlier record, cancelled sessions ignored, 0 kg sets); route order; history names; lift history sets, first-session flag, same-day order, limit 500 and 501, the 1000-row cap.
