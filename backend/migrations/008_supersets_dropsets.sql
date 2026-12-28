-- 008: superset groups on routines and logged sets, plus drop_index for dropsets.
-- Adds three columns, no indexes, no data changes, and no RLS changes (existing
-- row policies cover new columns). No unique constraint on set numbers because
-- old rows may not satisfy it. Safe to run more than once.
BEGIN;

ALTER TABLE routine_exercises
  ADD COLUMN IF NOT EXISTS superset_group smallint;

ALTER TABLE routine_exercises DROP CONSTRAINT IF EXISTS routine_exercises_superset_group_check;
ALTER TABLE routine_exercises ADD CONSTRAINT routine_exercises_superset_group_check
  CHECK (superset_group IS NULL OR (superset_group >= 1 AND superset_group <= 100));

ALTER TABLE workout_sets_logged
  ADD COLUMN IF NOT EXISTS drop_index integer NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS superset_group smallint;

ALTER TABLE workout_sets_logged DROP CONSTRAINT IF EXISTS workout_sets_logged_drop_index_check;
ALTER TABLE workout_sets_logged ADD CONSTRAINT workout_sets_logged_drop_index_check
  CHECK (drop_index >= 0 AND drop_index <= 20);

ALTER TABLE workout_sets_logged DROP CONSTRAINT IF EXISTS workout_sets_logged_superset_group_check;
ALTER TABLE workout_sets_logged ADD CONSTRAINT workout_sets_logged_superset_group_check
  CHECK (superset_group IS NULL OR (superset_group >= 1 AND superset_group <= 100));

COMMIT;

NOTIFY pgrst, 'reload schema';
