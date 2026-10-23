# Live Schema Status & Verification (2026-10-22)

Supabase Project: `ryycjqqfralolbshuaru` (Region ap-northeast-2, Seoul)

## Probe Query (Step 1)
Run `docs/superpowers/notes/live-schema-probe.sql` in the Supabase Dashboard SQL Editor or via Claude Code.

Target CutRoute Tables (12):
1. `profiles`
2. `body_weight_log`
3. `routines`
4. `exercises`
5. `workout_sessions`
6. `workout_sets_logged`
7. `meals`
8. `cardio_sessions`
9. `steps`
10. `ai_reviews`
11. `workout_feedback`
12. `muscle_recovery_state`

### Expected Pre-migration State:
All 12 tables exist with row count = 0.

### Actual Run Results:
Run on 2026-10-23 by the Claude Code session through the Supabase connector. Read-only `SELECT` statements only; nothing was changed.

**Row counts:** all 12 CutRoute tables exist and have 0 rows.

**Columns:** match migrations 001 and 005 exactly. Notable current shapes (the old design):
- `exercises` is per-routine: `routine_id uuid NOT NULL` plus `target_sets`, `target_reps_min`, `target_reps_max`, `sort_order`; no `name_key`, no `is_archived`.
- `workout_sessions`: no `local_date`, no `client_id`. `workout_sets_logged`: no `exercise_name`, `rest_seconds`, `client_id`, `logged_at`.
- `meals`: no `source`, no `logged_at`; `meal_type` check allows only breakfast, lunch, dinner, snack.
- `cardio_sessions`: has `type text NOT NULL` and `distance_km`; no `activity_type`, no `intensity`.
- `ai_reviews`: `review_type` check allows `workout`, `meal`, `weekly`; column is `content`.
- `profiles`: no `timezone`, no `weekly_rate_kg`. `numeric` columns carry no precision/scale in `information_schema` (cosmetic).
- No `init_schema` effects were visible on these 12 tables. That migration (2026-06-02) appears to belong to the other apps (the `public` schema also holds the pgvector functions and `journl_update_updated_at`).

**Constraints:** only the checks and uniques from 001 and 005 exist: `ai_reviews_review_type_check`, `meals_meal_type_check`, `profiles` gender/goal/goal_type/activity_level checks, `workout_feedback_rpe_check`, `workout_sessions_status_check`, unique `(user_id, date)` on `body_weight_log` and `steps`, unique `(user_id, muscle_group)` on `muscle_recovery_state`. No numeric range checks exist anywhere except RPE.

**Policies and triggers:** every CutRoute table has one `FOR ALL` own-rows policy and a `BEFORE UPDATE` `update_updated_at_column()` trigger. `auth.users` carries `on_auth_user_created` (AFTER INSERT, `handle_new_user()`, SECURITY DEFINER): it is live today and creates a CutRoute profile for every sign-up in the shared project. Migration 006 drops it.

**Dependencies (safety check for `DROP TABLE exercises CASCADE`):** the only foreign keys that point at CutRoute tables come from other CutRoute tables (`workout_sets_logged_exercise_id_fkey` is the only one that points at `exercises`, and 006 drops it first). No foreign key from `workout_exercises`, `journl_*` or any other app points at a CutRoute table, and no view or rule depends on `exercises`. The cascade cannot reach another app's objects.

### Review of the draft `006_cutroute_data_model.sql` against these facts

The draft is consistent with the live state and the plan. Recommended changes before it is applied (to be made by the builder, then shown to the owner for approval):
1. `workout_sessions.local_date` is added as `NOT NULL DEFAULT CURRENT_DATE`. The table is empty, so drop the default (add the column `NOT NULL` with no default) so a missing value fails loudly instead of silently becoming the UTC date.
2. `workout_sets_logged.exercise_name` is added as `NOT NULL DEFAULT ''`. Same fix: no default.
3. Add `CHECK` that `target_reps_min <= target_reps_max` on `routine_exercises` when both are set.
4. The `ADD CONSTRAINT workout_sets_logged_exercise_id_fkey` and the profile/meals/cardio check constraints are not re-runnable if the transaction is repeated. That is acceptable for a one-shot migration inside `BEGIN ... COMMIT`; do not apply it twice.
5. Everything else (closed lists, limits, RLS and updated_at triggers on the two new tables, dropping `handle_new_user`) matches the plan and the live state.

**Status: APPLIED on 2026-10-23** (live migration version `20261023051440`, name `006_cutroute_data_model`), after the owner's explicit "apply it". It was applied through the Supabase connector with the file's `BEGIN;` and `COMMIT;` lines removed (the whole script runs as one transaction). The SQL is otherwise identical to `backend/migrations/006_cutroute_data_model.sql` at commit `9d29d51`. Do not apply it again.

**Verification after applying (read-only):**
- New tables `exercises` (catalog) and `routine_exercises` exist, both with row-level security on and one own-rows policy each.
- New columns exist: `profiles.timezone`, `profiles.weekly_rate_kg`, `workout_sessions.local_date`, `workout_sessions.client_id`, `workout_sets_logged.exercise_name`, `.rest_seconds`, `.client_id`, `.logged_at`, `meals.source`, `meals.logged_at`, `cardio_sessions.activity_type`, `.intensity`, `exercises.name_key`, `.is_archived`, and `ai_reviews.review_text` (renamed from `content`).
- `meals_meal_type_check` now includes `beverage`; `ai_reviews_review_type_check` is `daily_workout`, `daily_meal`, `weekly`.
- The `on_auth_user_created` trigger on `auth.users` and the `handle_new_user()` function are gone (0 rows each).
- All CutRoute tables still have 0 rows. The other apps' tables (`journl_*`, `workout_exercises`, `claims`, `results`, `bias_ratings`, `eval_runs`) are still present, unchanged in count and in their row-level-security state.
- Known and out of scope: `claims`, `results`, `bias_ratings`, `eval_runs` still have row-level security off (see the design doc, section 11).
