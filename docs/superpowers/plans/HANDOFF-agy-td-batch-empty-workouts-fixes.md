# Empty workouts review fix

Commit message: `fix: read only the sets of the workouts being listed`.

`filter_counted_completed_sessions` reads **every** completed set the user has ever logged, so marking one month on the calendar costs more with every workout. The calendar and the history load often.

- Read only the sets of the completed sessions passed in: `.in_("session_id", batch)` with batches of at most 100 ids, each batch paged with `fetch_all_rows`. No completed sessions: no sets query.
- Behaviour does not change.
- Tests first: with sessions outside the requested month that have sets, the calendar's sets query names only that month's sessions; 250 sessions are read in three batches and all are counted correctly; the more-than-1,000-sets test still passes.

## Final message

The backend test count you actually got, the commit hash, and anything you noticed and did not fix.
