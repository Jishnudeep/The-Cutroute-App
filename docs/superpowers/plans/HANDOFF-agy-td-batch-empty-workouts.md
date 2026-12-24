# Batch: empty workouts

Commit message: `fix: empty workouts no longer count and can be discarded`. The user approved both fixes. No migration, no new column. This replaces the master brief's "do not change" line about the calendar and the Discard button.

**The rule:** a finished workout counts as training only if it has at least one set with `completed = true`. Use `filter_counted_sessions_and_sets` (or one shared helper built on it), as the statistics do, so the lists cannot drift apart. In-progress and cancelled sessions behave as before.

Tests first, through the HTTP client fixture for the server and the real app for the screen.

## 1. Server: what counts

- `GET /api/workouts/calendar`: a day is listed only if it has a counted workout. Page through sessions and sets (`fetch_all_rows`); a month can pass 1,000 set rows. Never build an `in_` list of unbounded length.
- `GET /api/workouts/history` (both `days` and `month`): leave out completed sessions that are not counted. This is what the day picker, the next-routine choice and Today read. In-progress and cancelled rows stay as they are now.
- `POST /api/workouts/{id}/feedback`: the muscles that get a recovery timer come from completed sets only.
- `PUT /api/workouts/{id}/finish`: `sets_logged` and `muscle_groups` count completed sets only, so a workout with only unticked sets shows "No sets logged".
- `GET /api/workouts/{id}` is unchanged.
- The statistics, lifts and AI review snapshots already apply the rule. Add one test that a review is refused for a day whose only workout is empty, if there is none.

## 2. Server: discard

`DELETE /api/workouts/{id}`:

- A completed workout with **no** completed set: mark it `cancelled` and return 200, as for a running one. Never delete a row.
- A completed workout with any completed set: 409, as now.
- Someone else's workout: 404. A running workout: as now.
- The server reads the sets itself (this user's, this session's). Nothing from the app is trusted.
- A second discard of the same workout returns 200 and changes nothing.

## 3. App

On the "No sets logged" screen, after a successful discard the app leaves the screen and everything that lists workouts reloads: the Workouts calendar, the month calendars and statistics on Progress, the history used for the next routine, and recovery. On failure it stays, says why, and the workout is kept. A double tap sends one request.

## Tests that must exist

- An empty and a real workout on the same day: the day is listed; history has only the real one.
- A day with only an empty workout: not listed.
- A workout whose only sets are not completed: not listed, excluded from history, can be discarded, starts no recovery timer, and finishing it reports 0 sets.
- Discard: empty completed, completed with a completed set (409, unchanged), another user's (404), running, twice.
- Calendar with more than 1,000 sets in a month.
- App: discard from "No sets logged" leaves and the calendar is requested again; a failed discard stays on the screen.

## Final message

The test counts you actually got (backend and full `flutter test`), the commit hash, and anything you noticed and did not fix.
