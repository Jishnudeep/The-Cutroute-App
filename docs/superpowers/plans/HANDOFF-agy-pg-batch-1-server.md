# Step 2, batch 1: server

Read `HANDOFF-agy-progress.md` first. Commit message: `feat: weight trend, daily meals, workout stats and lift list endpoints`

No app code changes in this batch (test fakes under `cutroute-ui/test/` also stay untouched). The app batches rely on the contract below, so keep the field names exactly. Put logic in services, not routers.

First, move `fetch_all_rows` and `MAX_QUERY_ROWS` to a neutral module (`services/query.py`) and keep the existing importers working. Add a helper there for `in_()` filters over many ids: split into blocks of 100 and page each block (a long id list makes the request URL too long).

## 1. `GET /api/weight/trend` (new)

A **pure function** in `services/weight_trend.py` (no database, no clock: `today` is an argument) plus a thin endpoint. It reads **all** of the user's weigh-ins (paged, ordered by date) and the profile (`timezone`, `goal`, `target_weight_kg`, `weekly_rate_kg`, `maintenance_calories`, `daily_calorie_target`).

```json
{
  "points": [{"date": "2026-12-20", "weight_kg": 82.4, "trend_kg": 82.71}],
  "trend_kg": 82.7, "latest_weight_kg": 82.4, "latest_date": "2026-12-22",
  "stale": false,
  "average_7d_kg": 82.8,
  "weekly_rate_kg": -0.5,
  "changes": [{"days": 7, "change_kg": -0.5}, {"days": 14, "change_kg": -1.0}],
  "target_weight_kg": 78.0, "to_target_kg": 4.7, "target_reached": false,
  "pace": {"status": "on_pace", "planned_weekly_rate_kg": -0.5},
  "projection": {"date": "2027-02-19", "reason": null, "weigh_ins_needed": 0, "days_needed": 0}
}
```

- `points`: every weigh-in, oldest first. With none: empty list, every number null.
- **Trend:** it must smooth the slope as well as the level (Holt's double exponential smoothing), because a plain EWMA reads about 0.6 kg high on a steady cut. Handle gaps by day count: with a gap of `d` days, predict `level + slope*d`, and use `1-(1-a)^d` for each smoothing factor. Start level and slope from a straight-line fit of the weigh-ins in the first 14 days when there are at least 3 spanning 7 or more days, else the first weight with slope 0. `alpha = 0.1` and `beta = 0.1` work.
  Required tests (they decide, not the constants), with a 0.5 kg a week cut over 90 daily weigh-ins: without noise the trend is within 0.1 kg of the true weight from day 21 on; with up to 0.6 kg of repeating noise, within 0.3 kg; one +1.5 kg spike moves the trend by less than 0.3 kg; 60 days of cut then 30 flat days ends within 0.3 kg; weigh-ins every third day still end within 0.2 kg; a flat series gives a flat trend and a zero rate.
- `trend_kg` is the latest trend value, 1 decimal. Point trends are 2 decimals.
- `stale`: the latest weigh-in is more than 14 days before today. When stale, `average_7d_kg`, `weekly_rate_kg`, every change, `pace.status` and the projection date are null (projection reason `stale`). `trend_kg` and the latest weight stay.
- `average_7d_kg`: mean of the weigh-ins dated within the 7 days ending on `latest_date`.
- `changes`: for 7, 14, 30 and 90 days: latest trend minus the trend `N` days before `latest_date` (interpolate linearly between points), 1 decimal. Include an entry only when the history really covers the period: the first weigh-in is on or before `latest_date - N`, and at least one weigh-in besides the latest is dated on or after `latest_date - N`. Leave the entry out otherwise, never send 0.
- **Enough data** for a rate: at least 3 weigh-ins dated within the 30 days ending on `latest_date`, spanning at least 10 days. `weekly_rate_kg` = change of the trend over the last 14 days (or since the first weigh-in if the history is shorter), divided by those days, times 7, 2 decimals. Otherwise null.
- `to_target_kg`: distance between the 1-decimal trend and the target, never negative, null without a target or a trend. Direction: `lose_fat`/`lose_weight` mean down, `hypertrophy` means up, otherwise whichever side the target is. `target_reached` when the trend is at or past it in that direction.
- `pace`: only when the goal is a lose goal or `hypertrophy`, and `maintenance_calories` and `daily_calorie_target` are both set. `planned_weekly_rate_kg = (daily_calorie_target - maintenance_calories) * 7 / 7700`, 2 decimals (negative on a cut; this already includes the calorie floor). Null planned rate, or one on the wrong side of zero for the goal, gives a null `pace` object. With no actual rate the status is null. Otherwise compare speed in the planned direction with the planned speed, tolerance `max(0.1, 25% of planned)`: `on_pace`, `ahead` (faster) or `behind` (slower or the other way).
- `projection.date`: only with enough data, a target not yet reached, and a rate of at least 0.05 kg a week **towards** the target, and at most 2 years away. `latest_date + (target - trend) / weekly_rate * 7` days. Otherwise `date` is null and `reason` is the first that applies: `stale`, `no_target`, `reached`, `need_weigh_ins` (with `weigh_ins_needed` = 3 minus the count, so 3 with none), `need_days` (with `days_needed` = 10 minus the span), `not_heading`, `too_far`.

## 2. `GET /api/meals/daily?days=N` (new, `1 <= N <= 400`)

```json
[{"date": "2026-12-20", "calories": 2110, "protein_g": 175.0, "carbs_g": 204.0, "fat_g": 63.0,
  "fiber_g": 24.0, "meal_count": 4, "fiber_meal_count": 3}]
```

- One row per day that has at least one meal, oldest first, window `[today - (N-1), ...]` in the user's timezone (no upper bound, like the other window endpoints). Days with nothing logged are **absent**, never zero.
- `fiber_meal_count` counts meals whose `fiber_g` is not null (0 is filled in). `fiber_g` is null when that count is 0.
- Paged; test with more than 1,000 meals and check the totals of the oldest and newest day.
- `/api/meals/summary`: `consumed` gains `meal_count` and `fiber_meal_count`. Everything else unchanged.

## 3. `GET /api/workouts/stats?weeks=N` (new, `1 <= N <= 53`, default 12)

Declare it **above** `/{id}` or "stats" is read as an id (test that).

```json
{
  "weeks": [{"week_start": "2026-10-05", "volume_kg": 26500.0, "sets": 70, "minutes": 230, "sessions": 4}],
  "last_7_days": {"volume_kg": 33500.0, "sets": 79, "minutes": 250, "sessions": 4},
  "muscles": [{"muscle_group": "quads", "sets_7d": 14, "avg_sets_4w": 13.5}],
  "first_workout_date": "2026-03-02"
}
```

- `weeks`: exactly `N` entries, oldest first, the last one the current (unfinished) Monday-to-Sunday week of the user's today. Weeks with no training are zeros.
- Counted: **completed sessions that have at least one completed set**, and completed sets only, grouped by the session's `local_date`. `minutes` sums `compute_duration_minutes`.
- `last_7_days`: the 7 days ending today.
- **Share the calculation with `services/ai/review_snapshot.py`** (move the "which sessions and sets count, sets and volume per day" logic into one service both call). The review snapshot's output must not change: its existing tests pass unchanged. Add a test that, for the same data, `last_7_days` sessions, sets and volume equal the weekly review snapshot's totals, including a cancelled session, an in-progress session, an uncompleted set and a completed session with no sets.
- `muscles`: from each set's exercise `muscle_group` (archived exercises count; a set whose exercise no longer exists counts in the totals but in no muscle). `sets_7d` = last 7 days. `avg_sets_4w` = sets in the 28 days ending today divided by 4, 1 decimal, **null unless the first counted workout is at least 28 days old** (before that there is no usual week). Include muscles with either number above zero, ordered by `sets_7d` desc, then average desc, then name.
- `first_workout_date`: `local_date` of the earliest counted workout ever, or null.
- Paged; test with more than 1,000 sets inside the window, and with more than 100 sessions.

## 4. `GET /api/exercises/lifts` (new)

Every exercise the user has logged in a completed session, for the Lifts list, in one request.

```json
[{"exercise_id": "...", "name": "Bench press", "muscle_group": "chest", "bodyweight": false,
  "points": [{"session_id": "...", "local_date": "2026-12-20", "top_weight_kg": 80.0, "top_reps": 8}]}]
```

- Which sets count: the same rule as `GET /api/exercises/{id}/history`, so the list and the detail screen never disagree. Test that for one exercise they give the same heaviest weight and reps per session.
- `points`: one per session, oldest first (by `start_time`), within the last 400 days; an exercise whose last session is older still has that one latest point.
- `bodyweight`: every logged set of that exercise (all time) is 0 kg.
- Exercises ordered by latest session, newest first, then name. Archived ones included; sets of exercises that no longer exist skipped.
- One query per table, paged, no per-exercise requests. Do not filter sets with a long `in_` of session ids. Test with more than 1,000 sets.

## 5. Small things

- `GET /api/cardio/sessions` and `GET /api/cardio/steps`: `days` up to **400** (the year view needs whole weeks), default stays 7. Page both queries; test 400, 401 and more than 1,000 cardio sessions.
- `GET /api/reviews/quota` (new): `{"daily_limit": 10, "remaining": 7}` for the signed-in user, from the same in-memory limiter, resetting at the user's midnight. Reading it must not use one up. Test across midnight with the limiter's clock.
- `PUT /api/profiles/me`: `step_goal` accepts 1 to 100,000 or null (no goal); 0 and negatives are rejected. Saving only `weight_kg` or only `step_goal` must leave the four daily targets and maintenance calories unchanged (test).

## Tests

For every endpoint: the full shape, empty data, another person's rows never appear, invalid parameters give 422, and the midnight cases (set `backend.services.dates.utc_now` to 23:59 and 00:01 local time in a zone far from UTC, for example `Asia/Kolkata` and `America/Los_Angeles`, and check which week or day the data lands in).
