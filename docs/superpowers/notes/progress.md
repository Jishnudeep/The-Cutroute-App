# Progress Log: CutRoute Plan 1

Started: 2026-10-23

| Task | What changed | Test result | Surprises / Notes |
|---|---|---|---|
| Initial | Committed Plan 1 and Antigravity handoff docs | N/A | Branch: claude/relaxed-banach-8ec393 |
| Task 1 | Added dev dependencies to `pyproject.toml`, implemented `FakeSupabase`, `FakeQuery`, `FakeResponse`, `FakeUniqueViolation` in `backend/tests/fakes.py`, fixtures in `conftest.py`, modified `backend/config.py` for `.env`-less instantiation. | `pytest backend/tests -q`: 3 passed, 3 warnings in 0.04s | Pytest runs from worktree root against `backend/tests`; `pythonpath = ["..", "."]` handles `backend.*` imports. |
| Task 2 | Created `backend/schemas/common.py` with `StrEnum`s (`MuscleGroup`, `MealType`, `CardioType`, `Intensity`, `Gender`, `Goal`, `ActivityLevel`), numeric limits/constants, and Pydantic annotated types (`Age`, `HeightCm`, `WeightKg`, `Reps`, `SetWeightKg`, `Rpe`, `Name`, `Notes`). | `pytest backend/tests -q`: 36 passed in 0.08s | All 33 boundary tests and enum value assertions pass. |
| Task 3 | Updated `backend/services/calorie_calculator.py` with floor logic (1500 male, 1200 female), rate cap (`min(1.0, 0.01*weight)`), `PlanRefusedError` (BMI < 18.5, target >= current for lose), and protein=2.0g/kg. Updated `backend/schemas/profiles.py` with common types, weekly_rate_kg, timezone. Updated `backend/routers/profiles.py` to compare against `None` and return 422 on refusal. | `pytest backend/tests -q`: 46 passed in 0.10s | Legitimate zero-like values no longer falsely trip missing field checks. |
| Task 4 | Created `backend/services/dates.py` providing `local_date`, `today_in`, `month_bounds`, and `validate_timezone` using `zoneinfo` with `dateutil.tz` fallback for Windows. | `pytest backend/tests -q`: 53 passed in 0.36s | Windows lacks OS tzdata directory; `dateutil.tz` fallback handles IANA zones cleanly without new packages. |
| Task 5 | Live schema verified (all 12 CutRoute tables present, empty). Created `backend/migrations/006_cutroute_data_model.sql` with recommended fixes (no defaults on `local_date` and `exercise_name`, `target_reps_min <= target_reps_max` check), `docs/superpowers/notes/live-schema-probe.sql`, updated `.env.example`. | N/A (SQL migration prepared, awaiting owner to apply) | All 12 tables have 0 rows; cascade on `exercises` safe from touching non-CutRoute tables. |
