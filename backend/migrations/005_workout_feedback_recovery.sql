-- 005_workout_feedback_recovery.sql

-- workout_feedback table
CREATE TABLE IF NOT EXISTS workout_feedback (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id uuid NOT NULL REFERENCES workout_sessions(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  rpe integer NOT NULL CHECK (rpe >= 1 AND rpe <= 10),
  rpe_descriptor text NOT NULL,
  private_note text,
  affected_muscle_groups jsonb DEFAULT '[]'::jsonb,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- muscle_recovery_state table
CREATE TABLE IF NOT EXISTS muscle_recovery_state (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  muscle_group text NOT NULL,
  last_session_id uuid REFERENCES workout_sessions(id) ON DELETE SET NULL,
  last_trained_at timestamptz,
  last_rpe integer,
  full_recovery_at timestamptz,
  base_recovery_hours integer NOT NULL,
  effective_recovery_hours numeric(5,2) NOT NULL,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  UNIQUE(user_id, muscle_group)
);

-- Enable RLS
ALTER TABLE workout_feedback ENABLE ROW LEVEL SECURITY;
ALTER TABLE muscle_recovery_state ENABLE ROW LEVEL SECURITY;

-- RLS Policies
DROP POLICY IF EXISTS "Users can CRUD own workout_feedback" ON workout_feedback;
CREATE POLICY "Users can CRUD own workout_feedback" ON workout_feedback
  FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS "Users can CRUD own muscle_recovery_state" ON muscle_recovery_state;
CREATE POLICY "Users can CRUD own muscle_recovery_state" ON muscle_recovery_state
  FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

-- Indexes
CREATE INDEX IF NOT EXISTS idx_workout_feedback_session ON workout_feedback(session_id);
CREATE INDEX IF NOT EXISTS idx_workout_feedback_user ON workout_feedback(user_id);
CREATE INDEX IF NOT EXISTS idx_muscle_recovery_state_user ON muscle_recovery_state(user_id);

-- Triggers for updated_at
DROP TRIGGER IF EXISTS update_workout_feedback_updated_at ON workout_feedback;
CREATE TRIGGER update_workout_feedback_updated_at BEFORE UPDATE ON workout_feedback FOR EACH ROW EXECUTE PROCEDURE update_updated_at_column();

DROP TRIGGER IF EXISTS update_muscle_recovery_state_updated_at ON muscle_recovery_state;
CREATE TRIGGER update_muscle_recovery_state_updated_at BEFORE UPDATE ON muscle_recovery_state FOR EACH ROW EXECUTE PROCEDURE update_updated_at_column();
