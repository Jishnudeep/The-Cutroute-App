ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON profiles FOR ALL USING (id = auth.uid()) WITH CHECK (id = auth.uid());

ALTER TABLE body_weight_log ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON body_weight_log FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

ALTER TABLE routines ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON routines FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

ALTER TABLE exercises ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON exercises FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

ALTER TABLE workout_sessions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON workout_sessions FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

ALTER TABLE workout_sets_logged ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON workout_sets_logged FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

ALTER TABLE meals ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON meals FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

ALTER TABLE cardio_sessions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON cardio_sessions FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

ALTER TABLE steps ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON steps FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

ALTER TABLE ai_reviews ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON ai_reviews FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
