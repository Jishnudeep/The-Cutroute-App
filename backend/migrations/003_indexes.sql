CREATE INDEX idx_body_weight_log_user_date ON body_weight_log(user_id, date);
CREATE INDEX idx_workout_sessions_user_date ON workout_sessions(user_id, start_time);
CREATE INDEX idx_meals_user_date ON meals(user_id, date);
CREATE INDEX idx_cardio_sessions_user_date ON cardio_sessions(user_id, date);
CREATE INDEX idx_steps_user_date ON steps(user_id, date);
CREATE INDEX idx_ai_reviews_user_type ON ai_reviews(user_id, review_type, date);
CREATE INDEX idx_exercises_routine ON exercises(routine_id);
CREATE INDEX idx_workout_sets_session ON workout_sets_logged(session_id);
