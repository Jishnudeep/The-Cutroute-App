-- 006_cutroute_data_model.sql
-- CutRoute Data Model Migration: Catalog exercises, routine_exercises, safety limits, local dates, and closed lists.

BEGIN;

-- 1. Precondition: Ensure old exercises table is empty before dropping
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'exercises') THEN
    IF (SELECT count(*) FROM exercises) > 0 THEN
      RAISE EXCEPTION 'Precondition failed: exercises table has rows. Manual catalog migration required.';
    END IF;
  END IF;
END $$;

-- 2. Profiles: Add timezone, weekly_rate_kg, and strict limit checks
ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS timezone text NOT NULL DEFAULT 'UTC',
  ADD COLUMN IF NOT EXISTS weekly_rate_kg numeric(3,2);

ALTER TABLE profiles DROP CONSTRAINT IF EXISTS profiles_age_check;
ALTER TABLE profiles ADD CONSTRAINT profiles_age_check
  CHECK (age IS NULL OR (age >= 18 AND age <= 100));

ALTER TABLE profiles DROP CONSTRAINT IF EXISTS profiles_height_cm_check;
ALTER TABLE profiles ADD CONSTRAINT profiles_height_cm_check
  CHECK (height_cm IS NULL OR (height_cm >= 120.0 AND height_cm <= 230.0));

ALTER TABLE profiles DROP CONSTRAINT IF EXISTS profiles_weight_kg_check;
ALTER TABLE profiles ADD CONSTRAINT profiles_weight_kg_check
  CHECK (weight_kg IS NULL OR (weight_kg >= 35.0 AND weight_kg <= 300.0));

ALTER TABLE profiles DROP CONSTRAINT IF EXISTS profiles_target_weight_kg_check;
ALTER TABLE profiles ADD CONSTRAINT profiles_target_weight_kg_check
  CHECK (target_weight_kg IS NULL OR (target_weight_kg >= 35.0 AND target_weight_kg <= 300.0));

-- 3. Replace per-routine exercises with per-user exercises catalog
-- First remove foreign key references to old exercises table
ALTER TABLE workout_sets_logged DROP CONSTRAINT IF EXISTS workout_sets_logged_exercise_id_fkey;
DROP TABLE IF EXISTS exercises CASCADE;

CREATE TABLE exercises (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name text NOT NULL,
  name_key text NOT NULL,
  muscle_group text NOT NULL CHECK (muscle_group IN (
    'chest', 'back', 'lats', 'traps', 'shoulders', 'rear_delts',
    'lower_back', 'glutes', 'quads', 'hamstrings', 'biceps',
    'triceps', 'forearms', 'abs', 'obliques', 'calves'
  )),
  equipment text,
  is_archived boolean NOT NULL DEFAULT false,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  UNIQUE(user_id, name_key)
);

ALTER TABLE exercises ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Users can CRUD own exercises" ON exercises;
CREATE POLICY "Users can CRUD own exercises" ON exercises
  FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

DROP TRIGGER IF EXISTS update_exercises_updated_at ON exercises;
CREATE TRIGGER update_exercises_updated_at BEFORE UPDATE ON exercises
  FOR EACH ROW EXECUTE PROCEDURE update_updated_at_column();

CREATE INDEX IF NOT EXISTS idx_exercises_user_id ON exercises(user_id);
CREATE INDEX IF NOT EXISTS idx_exercises_user_name_key ON exercises(user_id, name_key);

-- 4. Routine exercises (links routines to catalog exercises)
CREATE TABLE IF NOT EXISTS routine_exercises (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  routine_id uuid NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
  exercise_id uuid NOT NULL REFERENCES exercises(id) ON DELETE RESTRICT,
  sort_order integer NOT NULL DEFAULT 0,
  target_sets integer NOT NULL CHECK (target_sets >= 1 AND target_sets <= 20),
  target_reps_min integer CHECK (target_reps_min IS NULL OR (target_reps_min >= 0 AND target_reps_min <= 100)),
  target_reps_max integer CHECK (target_reps_max IS NULL OR (target_reps_max >= 0 AND target_reps_max <= 100)),
  start_weight_kg numeric(5,1) CHECK (start_weight_kg IS NULL OR (start_weight_kg >= 0.0 AND start_weight_kg <= 1000.0)),
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  CHECK (target_reps_min IS NULL OR target_reps_max IS NULL OR target_reps_min <= target_reps_max)
);

ALTER TABLE routine_exercises ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Users can CRUD own routine_exercises" ON routine_exercises;
CREATE POLICY "Users can CRUD own routine_exercises" ON routine_exercises
  FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

DROP TRIGGER IF EXISTS update_routine_exercises_updated_at ON routine_exercises;
CREATE TRIGGER update_routine_exercises_updated_at BEFORE UPDATE ON routine_exercises
  FOR EACH ROW EXECUTE PROCEDURE update_updated_at_column();

CREATE INDEX IF NOT EXISTS idx_routine_exercises_routine_id ON routine_exercises(routine_id);
CREATE INDEX IF NOT EXISTS idx_routine_exercises_user_id ON routine_exercises(user_id);

-- 5. Workout sessions: add local_date, client_id (table is empty, no default needed for local_date)
ALTER TABLE workout_sessions
  ADD COLUMN IF NOT EXISTS local_date date NOT NULL,
  ADD COLUMN IF NOT EXISTS client_id uuid;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'workout_sessions_user_id_client_id_key'
  ) THEN
    ALTER TABLE workout_sessions ADD CONSTRAINT workout_sessions_user_id_client_id_key UNIQUE(user_id, client_id);
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_workout_sessions_user_local_date ON workout_sessions(user_id, local_date);

-- 6. Workout sets logged: add exercise_name (no default), rest_seconds, client_id, logged_at, limits
ALTER TABLE workout_sets_logged
  ADD COLUMN IF NOT EXISTS exercise_name text NOT NULL,
  ADD COLUMN IF NOT EXISTS rest_seconds integer,
  ADD COLUMN IF NOT EXISTS client_id uuid,
  ADD COLUMN IF NOT EXISTS logged_at timestamptz NOT NULL DEFAULT now();

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'workout_sets_logged_user_id_client_id_key'
  ) THEN
    ALTER TABLE workout_sets_logged ADD CONSTRAINT workout_sets_logged_user_id_client_id_key UNIQUE(user_id, client_id);
  END IF;
END $$;

ALTER TABLE workout_sets_logged
  ADD CONSTRAINT workout_sets_logged_exercise_id_fkey
  FOREIGN KEY (exercise_id) REFERENCES exercises(id) ON DELETE SET NULL;

ALTER TABLE workout_sets_logged DROP CONSTRAINT IF EXISTS workout_sets_logged_rest_seconds_check;
ALTER TABLE workout_sets_logged ADD CONSTRAINT workout_sets_logged_rest_seconds_check
  CHECK (rest_seconds IS NULL OR (rest_seconds >= 0 AND rest_seconds <= 3600));

ALTER TABLE workout_sets_logged DROP CONSTRAINT IF EXISTS workout_sets_logged_reps_check;
ALTER TABLE workout_sets_logged ADD CONSTRAINT workout_sets_logged_reps_check
  CHECK (reps IS NULL OR (reps >= 0 AND reps <= 100));

ALTER TABLE workout_sets_logged DROP CONSTRAINT IF EXISTS workout_sets_logged_weight_kg_check;
ALTER TABLE workout_sets_logged ADD CONSTRAINT workout_sets_logged_weight_kg_check
  CHECK (weight_kg IS NULL OR (weight_kg >= 0.0 AND weight_kg <= 1000.0));

-- 7. Workout feedback: Unique on session_id
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'workout_feedback_session_id_key'
  ) THEN
    ALTER TABLE workout_feedback ADD CONSTRAINT workout_feedback_session_id_key UNIQUE(session_id);
  END IF;
END $$;

-- 8. Meals: beverage in meal_type, source, logged_at, bounds
ALTER TABLE meals DROP CONSTRAINT IF EXISTS meals_meal_type_check;
ALTER TABLE meals ADD CONSTRAINT meals_meal_type_check
  CHECK (meal_type IN ('breakfast', 'lunch', 'snack', 'dinner', 'beverage'));

ALTER TABLE meals
  ADD COLUMN IF NOT EXISTS source text NOT NULL DEFAULT 'manual' CHECK (source IN ('manual', 'photo', 'text', 'repeat')),
  ADD COLUMN IF NOT EXISTS logged_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE meals DROP CONSTRAINT IF EXISTS meals_calories_check;
ALTER TABLE meals ADD CONSTRAINT meals_calories_check
  CHECK (calories >= 0 AND calories <= 5000);

ALTER TABLE meals DROP CONSTRAINT IF EXISTS meals_protein_g_check;
ALTER TABLE meals ADD CONSTRAINT meals_protein_g_check
  CHECK (protein_g IS NULL OR (protein_g >= 0.0 AND protein_g <= 1000.0));

ALTER TABLE meals DROP CONSTRAINT IF EXISTS meals_carbs_g_check;
ALTER TABLE meals ADD CONSTRAINT meals_carbs_g_check
  CHECK (carbs_g IS NULL OR (carbs_g >= 0.0 AND carbs_g <= 1000.0));

ALTER TABLE meals DROP CONSTRAINT IF EXISTS meals_fat_g_check;
ALTER TABLE meals ADD CONSTRAINT meals_fat_g_check
  CHECK (fat_g IS NULL OR (fat_g >= 0.0 AND fat_g <= 1000.0));

ALTER TABLE meals DROP CONSTRAINT IF EXISTS meals_fiber_g_check;
ALTER TABLE meals ADD CONSTRAINT meals_fiber_g_check
  CHECK (fiber_g IS NULL OR (fiber_g >= 0.0 AND fiber_g <= 1000.0));

-- 9. Cardio & Steps: closed lists & duration/step bounds
ALTER TABLE cardio_sessions
  ADD COLUMN IF NOT EXISTS activity_type text CHECK (activity_type IS NULL OR activity_type IN ('walking', 'running', 'cycling', 'swimming', 'other')),
  ADD COLUMN IF NOT EXISTS intensity text CHECK (intensity IS NULL OR intensity IN ('low', 'moderate', 'high'));

ALTER TABLE cardio_sessions DROP CONSTRAINT IF EXISTS cardio_sessions_duration_minutes_check;
ALTER TABLE cardio_sessions ADD CONSTRAINT cardio_sessions_duration_minutes_check
  CHECK (duration_minutes >= 1 AND duration_minutes <= 600);

ALTER TABLE steps DROP CONSTRAINT IF EXISTS steps_step_count_check;
ALTER TABLE steps ADD CONSTRAINT steps_step_count_check
  CHECK (step_count >= 0 AND step_count <= 100000);

-- 10. AI Reviews: closed list and rename content to review_text
ALTER TABLE ai_reviews DROP CONSTRAINT IF EXISTS ai_reviews_review_type_check;
ALTER TABLE ai_reviews ADD CONSTRAINT ai_reviews_review_type_check
  CHECK (review_type IN ('daily_workout', 'daily_meal', 'weekly'));

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns WHERE table_name = 'ai_reviews' AND column_name = 'content'
  ) THEN
    ALTER TABLE ai_reviews RENAME COLUMN content TO review_text;
  END IF;
END $$;

-- 11. Drop legacy user creation trigger on auth.users (CutRoute backend handles profile creation)
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
DROP FUNCTION IF EXISTS handle_new_user();

COMMIT;
