-- 007: a profile setting that lets cardio calories count toward the daily
-- calorie budget. Off by default. Adds one column and changes no existing row
-- values. Safe to run more than once.
BEGIN;

ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS cardio_adds_to_budget boolean NOT NULL DEFAULT false;

COMMIT;

NOTIFY pgrst, 'reload schema';
