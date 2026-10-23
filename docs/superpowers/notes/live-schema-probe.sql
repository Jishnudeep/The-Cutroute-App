-- Read-only probe for CutRoute's 12 tables: verify existence and row counts
SELECT 
  table_name,
  (xpath('/row/cnt/text()', xml_count))[1]::text::int AS row_count
FROM (
  SELECT 
    table_name, 
    query_to_xml(format('select count(*) as cnt from %I', table_name), false, true, '') AS xml_count
  FROM information_schema.tables
  WHERE table_schema = 'public'
    AND table_name IN (
      'profiles',
      'body_weight_log',
      'routines',
      'exercises',
      'workout_sessions',
      'workout_sets_logged',
      'meals',
      'cardio_sessions',
      'steps',
      'ai_reviews',
      'workout_feedback',
      'muscle_recovery_state'
    )
) sub
ORDER BY table_name;
