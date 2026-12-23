import asyncio
from datetime import datetime, timedelta, timezone
import json
import logging
import uuid

from httpx import ASGITransport, AsyncClient
from postgrest.exceptions import APIError
import pytest

from backend.main import app
from backend.routers.meals import get_ai_provider as meals_get_ai_provider
from backend.routers.meals import get_estimate_rate_limiter
from backend.routers.reviews import get_review_rate_limiter
from backend.services.ai import get_ai_provider as shared_get_ai_provider
from backend.services.ai.provider import AIUnavailable, ImageInput
from backend.services.ai.rate_limit import EstimateRateLimiter
from backend.services.ai.review import REVIEW_SCHEMA


class StubReviewAIProvider:
    def __init__(
        self,
        response: dict | None = None,
        *,
        error: Exception | None = None,
        configured: bool = True,
    ):
        self.response = response or {
            "summary": "You logged 1 workout for 45 min.",
            "went_well": ["Steady work on Bench Press."],
            "try_next": ["Keep logging your sets next session."],
        }
        self.error = error
        self.is_configured = configured
        self.calls: list[dict] = []

    async def generate_json(
        self,
        *,
        instructions: str,
        text: str | None,
        image: ImageInput | None,
        schema: dict,
    ) -> dict:
        self.calls.append(
            {
                "instructions": instructions,
                "text": text,
                "image": image,
                "schema": schema,
            }
        )
        if self.error is not None:
            raise self.error
        return self.response


@pytest.fixture
def ai_stub():
    return StubReviewAIProvider()


@pytest.fixture
def clock_state():
    return {"now": datetime(2026, 12, 14, 12, 0, tzinfo=timezone.utc)}


@pytest.fixture
def review_overrides(ai_stub, clock_state, monkeypatch):
    monkeypatch.setattr("backend.services.dates.utc_now", lambda: clock_state["now"])
    monkeypatch.setattr("backend.routers.reviews.utc_now", lambda: clock_state["now"])
    limiter = EstimateRateLimiter(
        daily_cap=10,
        per_minute=None,
        daily_message="You've used today's {daily_cap} reviews. You can ask for more tomorrow.",
        clock=lambda: clock_state["now"],
    )
    app.dependency_overrides[meals_get_ai_provider] = lambda: ai_stub
    app.dependency_overrides[get_review_rate_limiter] = lambda: limiter
    yield limiter
    app.dependency_overrides.pop(meals_get_ai_provider, None)
    app.dependency_overrides.pop(get_review_rate_limiter, None)


def _seed_workout_day(fake_db, user_id: str = "user-a"):
    fake_db.tables["profiles"] = [
        {
            "id": user_id,
            "email": f"{user_id}@example.com",
            "name": "Secret User Name",
            "age": 29,
            "gender": "male",
            "height_cm": 178.0,
            "timezone": "UTC",
        }
    ]
    fake_db.tables["routines"] = [
        {"id": "r1", "user_id": user_id, "name": "Push Day"},
    ]
    fake_db.tables["exercises"] = [
        {"id": "ex-bench", "user_id": user_id, "name": "Bench Press", "name_key": "bench press", "muscle_group": "chest"},
        {"id": "ex-row", "user_id": user_id, "name": "5x5 Row", "name_key": "5x5 row", "muscle_group": "back"},
    ]
    fake_db.tables["workout_sessions"] = [
        # Earlier completed session (4 days before)
        {
            "id": "sess-prev",
            "user_id": user_id,
            "routine_id": "r1",
            "start_time": "2026-12-10T10:00:00+00:00",
            "end_time": "2026-12-10T10:40:00+00:00",
            "status": "completed",
            "local_date": "2026-12-10",
        },
        # Older session on target date
        {
            "id": "sess-today-1",
            "user_id": user_id,
            "routine_id": "r1",
            "start_time": "2026-12-14T08:00:00+00:00",
            "end_time": "2026-12-14T08:45:00+00:00",
            "status": "completed",
            "local_date": "2026-12-14",
        },
        # Newer session on target date with deleted routine (routine_id None)
        {
            "id": "sess-today-2",
            "user_id": user_id,
            "routine_id": "deleted-routine",
            "start_time": "2026-12-14T17:00:00+00:00",
            "end_time": "2026-12-14T17:20:00+00:00",
            "status": "completed",
            "local_date": "2026-12-14",
        },
    ]
    fake_db.tables["workout_sets_logged"] = [
        # Earlier session sets for Bench Press
        {
            "id": "sp1",
            "user_id": user_id,
            "session_id": "sess-prev",
            "exercise_id": "ex-bench",
            "exercise_name": "Bench Press",
            "set_number": 1,
            "reps": 8,
            "weight_kg": 80.0,
            "rest_seconds": 60,
            "completed": True,
            "logged_at": "2026-12-10T10:05:00+00:00",
        },
        # Incomplete set in earlier session (must be ignored)
        {
            "id": "sp2",
            "user_id": user_id,
            "session_id": "sess-prev",
            "exercise_id": "ex-bench",
            "exercise_name": "Bench Press",
            "set_number": 2,
            "reps": 10,
            "weight_kg": 100.0,
            "rest_seconds": 60,
            "completed": False,
            "logged_at": "2026-12-10T10:08:00+00:00",
        },
        # Today session 1: Bench Press then 5x5 Row
        {
            "id": "s1",
            "user_id": user_id,
            "session_id": "sess-today-1",
            "exercise_id": "ex-bench",
            "exercise_name": "Bench Press",
            "set_number": 1,
            "reps": 8,
            "weight_kg": 80.0,
            "rest_seconds": 60,
            "completed": True,
            "logged_at": "2026-12-14T08:05:00+00:00",
        },
        {
            "id": "s2",
            "user_id": user_id,
            "session_id": "sess-today-1",
            "exercise_id": "ex-bench",
            "exercise_name": "Bench Press",
            "set_number": 2,
            "reps": 8,
            "weight_kg": 82.5,
            "rest_seconds": 60,
            "completed": True,
            "logged_at": "2026-12-14T08:08:00+00:00",
        },
        {
            "id": "s3",
            "user_id": user_id,
            "session_id": "sess-today-1",
            "exercise_id": "ex-bench",
            "exercise_name": "Bench Press",
            "set_number": 3,
            "reps": 12,
            "weight_kg": 200.0,
            "rest_seconds": 60,
            "completed": False,  # Not completed -> excluded
            "logged_at": "2026-12-14T08:10:00+00:00",
        },
        {
            "id": "s4",
            "user_id": user_id,
            "session_id": "sess-today-1",
            "exercise_id": "ex-row",
            "exercise_name": "5x5 Row",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 60.0,
            "rest_seconds": 60,
            "completed": True,
            "logged_at": "2026-12-14T08:15:00+00:00",
        },
        # Today session 2: Bench Press (last_time should be sess-today-1, 0 days before!)
        {
            "id": "s5",
            "user_id": user_id,
            "session_id": "sess-today-2",
            "exercise_id": "ex-bench",
            "exercise_name": "Bench Press",
            "set_number": 1,
            "reps": 10,
            "weight_kg": 60.0,
            "rest_seconds": 60,
            "completed": True,
            "logged_at": "2026-12-14T17:05:00+00:00",
        },
    ]
    fake_db.tables["workout_feedback"] = [
        {
            "id": "fb1",
            "user_id": user_id,
            "session_id": "sess-today-1",
            "rpe": 8,
            "rpe_descriptor": "Very Hard",
            "private_note": "PRIVATE_DIARY_SECRET_SHOULD_NEVER_LEAK",
            "affected_muscle_groups": ["chest", "back"],
        },
    ]
    fake_db.tables["cardio_sessions"] = [
        {
            "id": "c1",
            "user_id": user_id,
            "type": "walking",
            "activity_type": "walking",
            "intensity": "low",
            "duration_minutes": 20,
            "calories_burned": 95,
            "distance_km": 1.8,
            "date": "2026-12-14",
            "created_at": "2026-12-14T18:00:00+00:00",
        }
    ]


# --- 401 Auth ---

@pytest.mark.asyncio
@pytest.mark.parametrize(
    "method,path,body",
    [
        ("GET", "/api/reviews", None),
        ("POST", "/api/reviews", {"review_type": "daily_workout", "date": "2026-12-14"}),
    ],
)
async def test_reviews_endpoints_require_auth_401(method, path, body):
    saved = dict(app.dependency_overrides)
    app.dependency_overrides.clear()
    try:
        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as anon:
            res = await anon.request(method, path, json=body)
        assert res.status_code == 401
        assert res.json()["detail"] == "Not signed in."
    finally:
        app.dependency_overrides.update(saved)


# --- Snapshot content & privacy ---

@pytest.mark.asyncio
async def test_daily_workout_snapshot_whole_object_and_private_note_isolation(
    client, fake_db, review_overrides, ai_stub, caplog
):
    _seed_workout_day(fake_db, "user-a")
    # Also seed another user's workout on the same day -> must never appear
    fake_db.tables["workout_sessions"].append(
        {
            "id": "sess-other-user",
            "user_id": "user-b",
            "routine_id": None,
            "start_time": "2026-12-14T09:00:00+00:00",
            "end_time": "2026-12-14T09:30:00+00:00",
            "status": "completed",
            "local_date": "2026-12-14",
        }
    )
    fake_db.tables["workout_sets_logged"].append(
        {
            "id": "s-other",
            "user_id": "user-b",
            "session_id": "sess-other-user",
            "exercise_id": "ex-other",
            "exercise_name": "OTHER_USER_LIFT",
            "set_number": 1,
            "reps": 5,
            "weight_kg": 140.0,
            "completed": True,
            "logged_at": "2026-12-14T09:05:00+00:00",
        }
    )

    ai_stub.response = {
        "summary": "You completed 2 sessions for 65 min total.",
        "went_well": ["Bench Press hit 82.5 kg across 2 sets."],
        "try_next": ["Keep steady on 5x5 Row."],
    }

    with caplog.at_level(logging.DEBUG):
        res = await client.post(
            "/api/reviews",
            json={"review_type": "daily_workout", "date": "2026-12-14"},
        )

    assert res.status_code == 201
    assert len(ai_stub.calls) == 1
    sent_snapshot = json.loads(ai_stub.calls[0]["text"])

    expected_snapshot = {
        "date": "2026-12-14",
        "weekday": "Monday",
        "sessions": [
            {
                "routine_name": "Push Day",
                "minutes": 45,
                "effort_rating": 8,
                "effort_words": "Very Hard",
                "exercises": [
                    {
                        "name": "Bench Press",
                        "sets": [
                            {"reps": 8, "weight_kg": 80},
                            {"reps": 8, "weight_kg": 82.5},
                        ],
                        "sets_count": 2,
                        "heaviest_weight_kg": 82.5,
                        "total_lifted_kg": 1300,
                        "last_time": {
                            "days_before": 4,
                            "sets": [{"reps": 8, "weight_kg": 80}],
                            "heaviest_weight_kg": 80,
                            "total_lifted_kg": 640,
                            "heaviest_weight_diff_kg": 2.5,
                            "total_lifted_diff_kg": 660,
                        },
                    },
                    {
                        "name": "5x5 Row",
                        "sets": [{"reps": 5, "weight_kg": 60}],
                        "sets_count": 1,
                        "heaviest_weight_kg": 60,
                        "total_lifted_kg": 300,
                        "last_time": None,
                    },
                ],
                "totals": {
                    "exercises": 2,
                    "sets": 3,
                    "total_lifted_kg": 1600,
                },
            },
            {
                "routine_name": None,
                "minutes": 20,
                "effort_rating": None,
                "effort_words": None,
                "exercises": [
                    {
                        "name": "Bench Press",
                        "sets": [{"reps": 10, "weight_kg": 60}],
                        "sets_count": 1,
                        "heaviest_weight_kg": 60,
                        "total_lifted_kg": 600,
                        "last_time": {
                            "days_before": 0,
                            "sets": [
                                {"reps": 8, "weight_kg": 80},
                                {"reps": 8, "weight_kg": 82.5},
                            ],
                            "heaviest_weight_kg": 82.5,
                            "total_lifted_kg": 1300,
                            "heaviest_weight_diff_kg": -22.5,
                            "total_lifted_diff_kg": -700,
                        },
                    }
                ],
                "totals": {
                    "exercises": 1,
                    "sets": 1,
                    "total_lifted_kg": 600,
                },
            },
        ],
        "effort_scale_max": 10,
        "totals": {
            "sessions": 2,
            "minutes": 65,
            "exercises": 2,
            "sets": 4,
            "total_lifted_kg": 2200,
            "cardio_sessions": 1,
            "cardio_minutes": 20,
        },
        "cardio": [
            {
                "activity_type": "walking",
                "intensity": "low",
                "duration_minutes": 20,
                "calories_burned": 95,
                "distance_km": 1.8,
            }
        ],
    }
    assert sent_snapshot == expected_snapshot
    assert isinstance(sent_snapshot["sessions"][0]["exercises"][0]["sets"][0]["weight_kg"], int)
    assert ai_stub.calls[0]["schema"] == REVIEW_SCHEMA
    assert ai_stub.calls[0]["image"] is None

    # Private note & user personal details must not appear anywhere
    raw_sent = ai_stub.calls[0]["text"]
    stored_row = fake_db.tables["ai_reviews"][0]
    for forbidden in (
        "PRIVATE_DIARY_SECRET_SHOULD_NEVER_LEAK",
        "rest_seconds",
        "Secret User Name",
        "user-a@example.com",
        "OTHER_USER_LIFT",
        "sess-today-1",
        "ex-bench",
    ):
        assert forbidden not in raw_sent
        assert forbidden not in json.dumps(stored_row)
        assert forbidden not in caplog.text

    # Fake DB must record that workout_feedback never selected * or private_note
    fb_selects = [cols for tbl, cols in fake_db.select_history if tbl == "workout_feedback"]
    assert len(fb_selects) >= 1
    for cols in fb_selects:
        assert "*" not in cols
        assert "private_note" not in cols

    # Logs must not leak snapshot, prompt, or answer
    assert "Push Day" not in caplog.text
    assert "You completed 2 sessions" not in caplog.text
    assert "Steady work on Bench Press" not in caplog.text
    assert "Use only the facts" not in caplog.text

    # Response omits input_snapshot and scores, and formats review_text
    body = res.json()
    assert "input_snapshot" not in body
    assert "scores" not in body
    assert stored_row["scores"] is None
    assert stored_row["input_snapshot"] == sent_snapshot
    assert body["review_text"] == (
        "You completed 2 sessions for 65 min total.\n\n"
        "What went well\n"
        "• Bench Press hit 82.5 kg across 2 sets.\n\n"
        "Try next\n"
        "• Keep steady on 5x5 Row."
    )


@pytest.mark.asyncio
async def test_daily_meal_snapshot_whole_object(client, fake_db, review_overrides, ai_stub):
    fake_db.tables["profiles"] = [
        {
            "id": "user-a",
            "email": "user-a@example.com",
            "name": "Alice",
            "age": 30,
            "gender": "female",
            "height_cm": 165.0,
            "timezone": "UTC",
            "goal": "lose_fat",
            "daily_calorie_target": 1800,
            "daily_protein_target_g": 130,
            "daily_carbs_target_g": 180,
            "daily_fat_target_g": 60,
        }
    ]
    fake_db.tables["meals"] = [
        {
            "id": "m2",
            "user_id": "user-a",
            "name": "Chicken bowl",
            "meal_type": "lunch",
            "calories": 650,
            "protein_g": 50.0,
            "carbs_g": 65.5,
            "fat_g": 20.0,
            "fiber_g": None,
            "source": "photo",
            "date": "2026-12-14",
            "logged_at": "2026-12-14T13:00:00+00:00",
            "created_at": "2026-12-14T13:00:00+00:00",
        },
        {
            "id": "m1",
            "user_id": "user-a",
            "name": "2 eggs and oats",
            "meal_type": "breakfast",
            "calories": 400,
            "protein_g": 22.0,
            "carbs_g": 44.5,
            "fat_g": 14.0,
            "fiber_g": 6.0,
            "source": "manual",
            "date": "2026-12-14",
            "logged_at": "2026-12-14T08:00:00+00:00",
            "created_at": "2026-12-14T08:00:00+00:00",
        },
        # Another user's meal on same date
        {
            "id": "m-other",
            "user_id": "user-b",
            "name": "Pizza",
            "meal_type": "dinner",
            "calories": 1200,
            "protein_g": 40.0,
            "carbs_g": 120.0,
            "fat_g": 50.0,
            "source": "manual",
            "date": "2026-12-14",
            "logged_at": "2026-12-14T19:00:00+00:00",
            "created_at": "2026-12-14T19:00:00+00:00",
        },
    ]
    ai_stub.response = {
        "summary": "You logged 1050 kcal across 2 meals.",
        "went_well": ["72 g protein so far."],
        "try_next": [],
    }

    res = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})
    assert res.status_code == 201
    sent = json.loads(ai_stub.calls[0]["text"])
    assert sent == {
        "date": "2026-12-14",
        "weekday": "Monday",
        "meals": [
            {
                "name": "2 eggs and oats",
                "meal_type": "breakfast",
                "calories": 400,
                "protein_g": 22,
                "carbs_g": 44.5,
                "fat_g": 14,
                "fiber_g": 6,
                "is_estimate": False,
            },
            {
                "name": "Chicken bowl",
                "meal_type": "lunch",
                "calories": 650,
                "protein_g": 50,
                "carbs_g": 65.5,
                "fat_g": 20,
                "fiber_g": None,
                "is_estimate": True,
            },
        ],
        "totals": {
            "meals": 2,
            "calories": 1050,
            "protein_g": 72,
            "carbs_g": 110,
            "fat_g": 34,
            "fiber_g": 6,
        },
        "estimated_meals": 1,
        "goal": "Lose fat",
        "targets": {
            "calories": {"target": 1800, "left": 750, "over": None},
            "protein_g": {"target": 130, "left": 58, "over": None},
            "carbs_g": {"target": 180, "left": 70, "over": None},
            "fat_g": {"target": 60, "left": 26, "over": None},
        },
    }
    # Empty try_next block left out
    assert res.json()["review_text"] == (
        "You logged 1050 kcal across 2 meals.\n\n"
        "What went well\n"
        "• 72 g protein so far."
    )


@pytest.mark.asyncio
async def test_weekly_snapshot_whole_object_and_weight_only_from_log(
    client, fake_db, review_overrides, ai_stub
):
    fake_db.tables["profiles"] = [
        {
            "id": "user-a",
            "email": "user-a@example.com",
            "timezone": "UTC",
            "weight_kg": 99.9,  # Must NOT be used; weight comes from body_weight_log only
            "goal": "hypertrophy",
            "daily_calorie_target": 2600,
            "daily_protein_target_g": 160,
        }
    ]
    fake_db.tables["workout_sessions"] = [
        {
            "id": "w1",
            "user_id": "user-a",
            "start_time": "2026-12-09T10:00:00+00:00",
            "end_time": "2026-12-09T10:45:00+00:00",
            "status": "completed",
            "local_date": "2026-12-09",
        },
        {
            "id": "w2",
            "user_id": "user-a",
            "start_time": "2026-12-12T10:00:00+00:00",
            "end_time": "2026-12-12T10:45:00+00:00",
            "status": "completed",
            "local_date": "2026-12-12",
        },
    ]
    fake_db.tables["workout_sets_logged"] = [
        {"id": "ws1", "user_id": "user-a", "session_id": "w1", "exercise_id": "e1", "exercise_name": "Squat", "set_number": 1, "reps": 5, "weight_kg": 100.0, "completed": True},
        {"id": "ws2", "user_id": "user-a", "session_id": "w1", "exercise_id": "e1", "exercise_name": "Squat", "set_number": 2, "reps": 5, "weight_kg": 100.0, "completed": True},
        {"id": "ws3", "user_id": "user-a", "session_id": "w2", "exercise_id": "e1", "exercise_name": "Squat", "set_number": 1, "reps": 5, "weight_kg": 105.0, "completed": True},
    ]
    fake_db.tables["workout_feedback"] = [
        {"id": "wf1", "user_id": "user-a", "session_id": "w1", "rpe": 7, "rpe_descriptor": "Hard", "private_note": "WEEKLY_SECRET_NOTE"},
    ]
    fake_db.tables["meals"] = [
        {"id": "wm1", "user_id": "user-a", "name": "Oats", "calories": 500, "protein_g": 30.0, "date": "2026-12-09"},
        {"id": "wm2", "user_id": "user-a", "name": "Steak", "calories": 800, "protein_g": 60.0, "date": "2026-12-09"},
        {"id": "wm3", "user_id": "user-a", "name": "Bowl", "calories": 700, "protein_g": 55.0, "date": "2026-12-14"},
    ]
    fake_db.tables["cardio_sessions"] = [
        {"id": "wc1", "user_id": "user-a", "activity_type": "running", "intensity": "moderate", "duration_minutes": 30, "date": "2026-12-10"},
    ]
    fake_db.tables["steps"] = [
        {"id": "st1", "user_id": "user-a", "step_count": 8000, "date": "2026-12-09"},
        {"id": "st2", "user_id": "user-a", "step_count": 10000, "date": "2026-12-14"},
    ]
    fake_db.tables["body_weight_log"] = [
        {"id": "bw1", "user_id": "user-a", "weight_kg": 80.2, "date": "2026-12-08"},
        {"id": "bw2", "user_id": "user-a", "weight_kg": 79.6, "date": "2026-12-14"},
    ]

    ai_stub.response = {
        "summary": "You trained 2 days and averaged 1000 kcal on logged meal days.",
        "went_well": ["Your weight changed by -0.6 kg."],
        "try_next": ["Log meals on more days next week."],
    }

    res = await client.post("/api/reviews", json={"review_type": "weekly", "date": "2026-12-14"})
    assert res.status_code == 201
    sent = json.loads(ai_stub.calls[0]["text"])
    assert sent == {
        "date": "2026-12-14",
        "window_days": 7,
        "effort_scale_max": 10,
        "days": [
            {
                "date": "2026-12-08",
                "weekday": "Tuesday",
                "workouts": 0,
                "sets": 0,
                "total_lifted_kg": 0,
                "effort_ratings": [],
                "meals": None,
                "calories": None,
                "protein_g": None,
                "cardio_minutes": 0,
                "steps": None,
                "weight_kg": 80.2,
            },
            {
                "date": "2026-12-09",
                "weekday": "Wednesday",
                "workouts": 1,
                "sets": 2,
                "total_lifted_kg": 1000,
                "effort_ratings": [7],
                "meals": 2,
                "calories": 1300,
                "protein_g": 90,
                "cardio_minutes": 0,
                "steps": 8000,
                "weight_kg": None,
            },
            {
                "date": "2026-12-10",
                "weekday": "Thursday",
                "workouts": 0,
                "sets": 0,
                "total_lifted_kg": 0,
                "effort_ratings": [],
                "meals": None,
                "calories": None,
                "protein_g": None,
                "cardio_minutes": 30,
                "steps": None,
                "weight_kg": None,
            },
            {
                "date": "2026-12-11",
                "weekday": "Friday",
                "workouts": 0,
                "sets": 0,
                "total_lifted_kg": 0,
                "effort_ratings": [],
                "meals": None,
                "calories": None,
                "protein_g": None,
                "cardio_minutes": 0,
                "steps": None,
                "weight_kg": None,
            },
            {
                "date": "2026-12-12",
                "weekday": "Saturday",
                "workouts": 1,
                "sets": 1,
                "total_lifted_kg": 525,
                "effort_ratings": [],
                "meals": None,
                "calories": None,
                "protein_g": None,
                "cardio_minutes": 0,
                "steps": None,
                "weight_kg": None,
            },
            {
                "date": "2026-12-13",
                "weekday": "Sunday",
                "workouts": 0,
                "sets": 0,
                "total_lifted_kg": 0,
                "effort_ratings": [],
                "meals": None,
                "calories": None,
                "protein_g": None,
                "cardio_minutes": 0,
                "steps": None,
                "weight_kg": None,
            },
            {
                "date": "2026-12-14",
                "weekday": "Monday",
                "workouts": 0,
                "sets": 0,
                "total_lifted_kg": 0,
                "effort_ratings": [],
                "meals": 1,
                "calories": 700,
                "protein_g": 55,
                "cardio_minutes": 0,
                "steps": 10000,
                "weight_kg": 79.6,
            },
        ],
        "totals": {
            "workouts": 2,
            "sets": 3,
            "total_lifted_kg": 1525,
            "meals": 3,
            "calories": 2000,
            "protein_g": 145,
            "cardio_minutes": 30,
            "steps": 18000,
        },
        "days_with_entries": {
            "workouts": 2,
            "meals": 2,
            "cardio": 1,
            "steps": 2,
            "weight": 2,
            "any": 5,
        },
        "days_without_entries": {
            "workouts": 5,
            "meals": 5,
            "cardio": 6,
            "steps": 5,
            "weight": 5,
        },
        "averages": {
            "calories": 1000,
            "protein_g": 72.5,
            "steps": 9000,
        },
        "averages_vs_targets": {
            "calories": {"target": 2600, "left": 1600, "over": None},
            "protein_g": {"target": 160, "left": 87.5, "over": None},
        },
        "weight": {
            "first_kg": 80.2,
            "last_kg": 79.6,
            "change_kg": -0.6,
        },
        "goal": "Build muscle",
        "daily_calorie_target": 2600,
        "daily_protein_target_g": 160,
    }
    assert "WEEKLY_SECRET_NOTE" not in ai_stub.calls[0]["text"]
    assert "99.9" not in ai_stub.calls[0]["text"]


# --- Timezones ---

@pytest.mark.asyncio
async def test_local_days_kolkata_and_los_angeles_when_differing_from_utc(
    client, fake_db, as_user, clock_state, review_overrides, ai_stub
):
    # At 2026-12-14 20:00 UTC:
    # - Asia/Kolkata (UTC+5:30) is 2026-12-15 01:30 (local today = 2026-12-15)
    # - America/Los_Angeles (UTC-8) is 2026-12-14 12:00 (local today = 2026-12-14)
    clock_state["now"] = datetime(2026, 12, 14, 20, 0, tzinfo=timezone.utc)
    fake_db.tables["profiles"] = [
        {"id": "user-a", "timezone": "Asia/Kolkata"},
        {"id": "user-b", "timezone": "America/Los_Angeles"},
    ]
    fake_db.tables["meals"] = [
        {"id": "mk", "user_id": "user-a", "name": "Dosa", "calories": 350, "protein_g": 10, "carbs_g": 50, "fat_g": 10, "meal_type": "breakfast", "date": "2026-12-15", "source": "manual"},
        {"id": "mla", "user_id": "user-b", "name": "Tacos", "calories": 500, "protein_g": 30, "carbs_g": 45, "fat_g": 20, "meal_type": "lunch", "date": "2026-12-14", "source": "manual"},
    ]
    ai_stub.response = {"summary": "Nice meals logged.", "went_well": [], "try_next": []}

    # Kolkata user can review 2026-12-15 and 2026-12-16 (today+1), NOT 2026-12-07 (8 days before 15)
    r_k = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-15"})
    assert r_k.status_code == 201
    r_k_old = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-07"})
    assert r_k_old.status_code == 422
    assert r_k_old.json()["detail"] == "You can review the last 7 days only."

    # Los Angeles user has local today 2026-12-14; 2026-12-16 is today+2 -> rejected!
    as_user("user-b")
    r_la = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})
    assert r_la.status_code == 201
    r_la_future = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-16"})
    assert r_la_future.status_code == 422
    assert r_la_future.json()["detail"] == "You can review the last 7 days only."


# --- Too little data messages ---

@pytest.mark.asyncio
async def test_too_little_data_messages_no_model_call_no_cap_and_keeps_existing(
    client, fake_db, clock_state, ai_stub, monkeypatch
):
    monkeypatch.setattr("backend.services.dates.utc_now", lambda: clock_state["now"])
    monkeypatch.setattr("backend.routers.reviews.utc_now", lambda: clock_state["now"])
    limiter = EstimateRateLimiter(
        daily_cap=1,
        per_minute=None,
        daily_message="You've used today's {daily_cap} reviews. You can ask for more tomorrow.",
        clock=lambda: clock_state["now"],
    )
    app.dependency_overrides[meals_get_ai_provider] = lambda: ai_stub
    app.dependency_overrides[get_review_rate_limiter] = lambda: limiter
    try:
        fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]

        # 1. daily_workout today -> no workouts
        r1 = await client.post("/api/reviews", json={"review_type": "daily_workout", "date": "2026-12-14"})
        assert r1.status_code == 422
        assert r1.json()["detail"] == "No workouts logged today. Log one, then come back for a review."

        # 2. daily_workout past day -> "that day"
        r2 = await client.post("/api/reviews", json={"review_type": "daily_workout", "date": "2026-12-12"})
        assert r2.status_code == 422
        assert r2.json()["detail"] == "No workouts logged that day. Log one, then come back for a review."

        # 3. daily_workout with in_progress session
        fake_db.tables["workout_sessions"] = [
            {"id": "s-prog", "user_id": "user-a", "status": "in_progress", "local_date": "2026-12-14", "start_time": "2026-12-14T10:00:00+00:00"}
        ]
        r3 = await client.post("/api/reviews", json={"review_type": "daily_workout", "date": "2026-12-14"})
        assert r3.status_code == 422
        assert r3.json()["detail"] == "Finish your workout first, then come back for a review."

        # 4. daily_meal today and past day
        r4 = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})
        assert r4.status_code == 422
        assert r4.json()["detail"] == "No meals logged today. Log one, then come back for a review."

        r5 = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-13"})
        assert r5.status_code == 422
        assert r5.json()["detail"] == "No meals logged that day. Log one, then come back for a review."

        # 5. weekly with entries on only 1 day (steps on 1 day) -> < 2 days
        fake_db.tables["steps"] = [{"id": "st1", "user_id": "user-a", "step_count": 5000, "date": "2026-12-14"}]
        r6 = await client.post("/api/reviews", json={"review_type": "weekly", "date": "2026-12-14"})
        assert r6.status_code == 422
        assert r6.json()["detail"] == "Not enough logged in the last 7 days. Log something on at least 2 days, then come back for a review."

        assert len(ai_stub.calls) == 0

        # Cap (1) was NOT consumed by any 422; seeding a meal for tomorrow succeeds!
        fake_db.tables["meals"] = [
            {"id": "m1", "user_id": "user-a", "name": "Eggs", "calories": 200, "protein_g": 14, "carbs_g": 2, "fat_g": 14, "meal_type": "breakfast", "date": "2026-12-15", "source": "manual"}
        ]
        ai_stub.response = {"summary": "200 kcal logged.", "went_well": [], "try_next": []}
        ok = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-15"})
        assert ok.status_code == 201
    finally:
        app.dependency_overrides.pop(meals_get_ai_provider, None)
        app.dependency_overrides.pop(get_review_rate_limiter, None)


@pytest.mark.asyncio
async def test_daily_workout_review_refused_for_empty_or_unticked_workout(
    client, fake_db, clock_state, ai_stub, monkeypatch
):
    monkeypatch.setattr("backend.services.dates.utc_now", lambda: clock_state["now"])
    monkeypatch.setattr("backend.routers.reviews.utc_now", lambda: clock_state["now"])
    limiter = EstimateRateLimiter(
        daily_cap=2,
        per_minute=None,
        daily_message="You've used today's {daily_cap} reviews. You can ask for more tomorrow.",
        clock=lambda: clock_state["now"],
    )
    app.dependency_overrides[meals_get_ai_provider] = lambda: ai_stub
    app.dependency_overrides[get_review_rate_limiter] = lambda: limiter
    try:
        fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
        fake_db.tables["workout_sessions"] = [
            {
                "id": "s-empty",
                "user_id": "user-a",
                "status": "completed",
                "local_date": "2026-12-14",
                "start_time": "2026-12-14T10:00:00+00:00",
                "end_time": "2026-12-14T10:05:00+00:00",
            },
            {
                "id": "s-unticked",
                "user_id": "user-a",
                "status": "completed",
                "local_date": "2026-12-13",
                "start_time": "2026-12-13T10:00:00+00:00",
                "end_time": "2026-12-13T10:20:00+00:00",
            },
        ]
        fake_db.tables["workout_sets_logged"] = [
            {
                "id": "set-u1",
                "user_id": "user-a",
                "session_id": "s-unticked",
                "exercise_id": "ex-1",
                "exercise_name": "Bench Press",
                "set_number": 1,
                "reps": 8,
                "weight_kg": 80.0,
                "completed": False,
            }
        ]

        r_empty = await client.post(
            "/api/reviews", json={"review_type": "daily_workout", "date": "2026-12-14"}
        )
        assert r_empty.status_code == 422
        assert r_empty.json()["detail"] == "No workouts logged today. Log one, then come back for a review."

        r_unticked = await client.post(
            "/api/reviews", json={"review_type": "daily_workout", "date": "2026-12-13"}
        )
        assert r_unticked.status_code == 422
        assert r_unticked.json()["detail"] == "No workouts logged that day. Log one, then come back for a review."

        assert len(ai_stub.calls) == 0
        assert limiter.remaining("user-a", "UTC") == 2
    finally:
        app.dependency_overrides.pop(meals_get_ai_provider, None)
        app.dependency_overrides.pop(get_review_rate_limiter, None)


# --- Existing review, redo, failure preservation, concurrency ---

@pytest.mark.asyncio
async def test_existing_returned_without_call_redo_replaces_and_keeps_old_on_failure(
    client, fake_db, clock_state, review_overrides, ai_stub
):
    fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
    fake_db.tables["meals"] = [
        {"id": "m1", "user_id": "user-a", "name": "Oats", "calories": 300, "protein_g": 10, "carbs_g": 50, "fat_g": 5, "meal_type": "breakfast", "date": "2026-12-14", "source": "manual"}
    ]
    ai_stub.response = {"summary": "First review 300 kcal.", "went_well": [], "try_next": []}

    r1 = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})
    assert r1.status_code == 201
    first_data = r1.json()
    assert len(ai_stub.calls) == 1

    # Calling again with redo=False returns stored 200 without calling AI
    r2 = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14", "redo": False})
    assert r2.status_code == 200
    assert r2.json()["id"] == first_data["id"]
    assert r2.json()["review_text"] == "First review 300 kcal."
    assert len(ai_stub.calls) == 1

    # Redo failure keeps old review untouched and returns 503
    ai_stub.error = AIUnavailable("down")
    r_fail = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14", "redo": True})
    assert r_fail.status_code == 503
    assert r_fail.json()["detail"] == "Reviews aren't available right now. Please try again later."
    assert len(fake_db.tables["ai_reviews"]) == 1
    assert fake_db.tables["ai_reviews"][0]["review_text"] == "First review 300 kcal."

    # Redo success replaces the same single row and moves updated_at and input_snapshot
    ai_stub.error = None
    fake_db.tables["meals"].append(
        {"id": "m2", "user_id": "user-a", "name": "Banana", "calories": 100, "protein_g": 1, "carbs_g": 25, "fat_g": 0, "meal_type": "snack", "date": "2026-12-14", "source": "manual"}
    )
    ai_stub.response = {"summary": "Updated review 400 kcal.", "went_well": [], "try_next": []}
    clock_state["now"] += timedelta(minutes=5)
    r_redo = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14", "redo": True})
    assert r_redo.status_code == 200
    assert r_redo.json()["id"] == first_data["id"]
    assert r_redo.json()["review_text"] == "Updated review 400 kcal."
    assert len(fake_db.tables["ai_reviews"]) == 1
    assert r_redo.json()["updated_at"] != first_data["updated_at"]
    assert fake_db.tables["ai_reviews"][0]["input_snapshot"]["totals"]["calories"] == 400


@pytest.mark.asyncio
async def test_concurrent_requests_leave_one_row(client, fake_db, review_overrides, ai_stub):
    fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
    fake_db.tables["meals"] = [
        {"id": "m1", "user_id": "user-a", "name": "Oats", "calories": 300, "protein_g": 10, "carbs_g": 50, "fat_g": 5, "meal_type": "breakfast", "date": "2026-12-14", "source": "manual"}
    ]
    ai_stub.response = {"summary": "300 kcal logged.", "went_well": [], "try_next": []}

    r1, r2 = await asyncio.gather(
        client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"}),
        client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"}),
    )
    assert r1.status_code in (200, 201)
    assert r2.status_code in (200, 201)
    assert len(fake_db.tables["ai_reviews"]) == 1
    assert r1.json()["id"] == r2.json()["id"]


# --- GET /api/reviews & user isolation ---

@pytest.mark.asyncio
async def test_get_reviews_orders_by_date_then_updated_at_no_upper_cutoff_and_user_isolation(
    client, fake_db, as_user, clock_state, review_overrides, ai_stub
):
    fake_db.tables["profiles"] = [
        {"id": "user-a", "timezone": "UTC"},
        {"id": "user-b", "timezone": "UTC"},
    ]
    fake_db.tables["ai_reviews"] = [
        {
            "id": "rev-old-out",
            "user_id": "user-a",
            "review_type": "daily_meal",
            "date": "2026-12-01",
            "review_text": "Too old for 7 days",
            "scores": None,
            "input_snapshot": {"secret": 1},
            "created_at": "2026-12-01T10:00:00+00:00",
            "updated_at": "2026-12-01T10:00:00+00:00",
        },
        {
            "id": "rev-d14-older",
            "user_id": "user-a",
            "review_type": "daily_meal",
            "date": "2026-12-14",
            "review_text": "Meal 14",
            "scores": None,
            "input_snapshot": {"secret": 2},
            "created_at": "2026-12-14T08:00:00+00:00",
            "updated_at": "2026-12-14T08:00:00+00:00",
        },
        {
            "id": "rev-d14-newer",
            "user_id": "user-a",
            "review_type": "daily_workout",
            "date": "2026-12-14",
            "review_text": "Workout 14",
            "scores": None,
            "input_snapshot": {"secret": 3},
            "created_at": "2026-12-14T11:00:00+00:00",
            "updated_at": "2026-12-14T11:00:00+00:00",
        },
        {
            "id": "rev-d15-ahead",
            "user_id": "user-a",
            "review_type": "weekly",
            "date": "2026-12-15",
            "review_text": "Phone ahead day",
            "scores": None,
            "input_snapshot": {"secret": 4},
            "created_at": "2026-12-14T12:00:00+00:00",
            "updated_at": "2026-12-14T12:00:00+00:00",
        },
        {
            "id": "rev-other-user",
            "user_id": "user-b",
            "review_type": "daily_meal",
            "date": "2026-12-14",
            "review_text": "User B review",
            "scores": None,
            "input_snapshot": {},
            "created_at": "2026-12-14T12:00:00+00:00",
            "updated_at": "2026-12-14T12:00:00+00:00",
        },
    ]

    res = await client.get("/api/reviews?days=7")
    assert res.status_code == 200
    items = res.json()
    assert [i["id"] for i in items] == ["rev-d15-ahead", "rev-d14-newer", "rev-d14-older"]
    for item in items:
        assert set(item.keys()) == {"id", "review_type", "date", "review_text", "created_at", "updated_at"}

    # User B only sees User B's review
    as_user("user-b")
    res_b = await client.get("/api/reviews?days=7")
    assert [i["id"] for i in res_b.json()] == ["rev-other-user"]

    # days bounds 1..30
    assert (await client.get("/api/reviews?days=0")).status_code == 422
    assert (await client.get("/api/reviews?days=31")).status_code == 422


# --- Date limits & extra fields ---

@pytest.mark.asyncio
async def test_post_reviews_rejects_unknown_fields_and_out_of_range_dates(
    client, fake_db, review_overrides, ai_stub
):
    fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
    fake_db.tables["meals"] = [
        {"id": "m1", "user_id": "user-a", "name": "Oats", "calories": 300, "protein_g": 10, "carbs_g": 50, "fat_g": 5, "meal_type": "breakfast", "date": "2026-12-07", "source": "manual"},
        {"id": "m2", "user_id": "user-a", "name": "Oats", "calories": 300, "protein_g": 10, "carbs_g": 50, "fat_g": 5, "meal_type": "breakfast", "date": "2026-12-15", "source": "manual"},
    ]
    ai_stub.response = {"summary": "300 kcal.", "went_well": [], "try_next": []}

    # Unknown field refused
    r_extra = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14", "extra": 1})
    assert r_extra.status_code == 422

    # 8 days before today (2026-12-06) and 2 days after today (2026-12-16) rejected
    for bad_date in ("2026-12-06", "2026-12-16"):
        r_bad = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": bad_date})
        assert r_bad.status_code == 422
        assert r_bad.json()["detail"] == "You can review the last 7 days only."

    # Exactly 7 days before (2026-12-07) and 1 day after (2026-12-15) accepted
    assert (await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-07"})).status_code == 201
    assert (await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-15"})).status_code == 201


# --- Cap, independence from estimates, local day reset, unconfigured ---

@pytest.mark.asyncio
async def test_review_cap_independent_of_estimates_and_resets_next_local_day(
    client, fake_db, clock_state, ai_stub, monkeypatch
):
    monkeypatch.setattr("backend.services.dates.utc_now", lambda: clock_state["now"])
    monkeypatch.setattr("backend.routers.reviews.utc_now", lambda: clock_state["now"])
    assert shared_get_ai_provider is meals_get_ai_provider

    review_limiter = EstimateRateLimiter(
        daily_cap=2,
        per_minute=None,
        daily_message="You've used today's {daily_cap} reviews. You can ask for more tomorrow.",
        clock=lambda: clock_state["now"],
    )
    estimate_limiter = EstimateRateLimiter(
        per_minute=6,
        daily_cap=1,
        clock=lambda: clock_state["now"],
    )
    app.dependency_overrides[meals_get_ai_provider] = lambda: ai_stub
    app.dependency_overrides[get_review_rate_limiter] = lambda: review_limiter
    app.dependency_overrides[get_estimate_rate_limiter] = lambda: estimate_limiter
    try:
        # Pacific/Honolulu (UTC-10): at 2026-12-15 08:00 UTC it is 2026-12-14 22:00 local
        clock_state["now"] = datetime(2026, 12, 15, 8, 0, tzinfo=timezone.utc)
        fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "Pacific/Honolulu"}]
        fake_db.tables["meals"] = [
            {"id": "m1", "user_id": "user-a", "name": "Oats", "calories": 300, "protein_g": 10, "carbs_g": 50, "fat_g": 5, "meal_type": "breakfast", "date": "2026-12-14", "source": "manual"}
        ]
        ai_stub.response = {"summary": "300 kcal.", "went_well": [], "try_next": []}

        # Use up the 1-call estimate cap -> review allowance must be unaffected
        ai_stub.response = {"dishes": [{"name": "Eggs", "calories": 150, "protein_g": 12, "carbs_g": 1, "fat_g": 10}], "confidence": "high"}
        assert (await client.post("/api/meals/estimate", json={"text": "eggs"})).status_code == 200
        assert (await client.post("/api/meals/estimate", json={"text": "eggs"})).status_code == 429

        ai_stub.response = {"summary": "300 kcal.", "went_well": [], "try_next": []}
        assert (await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})).status_code == 201
        assert (await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14", "redo": True})).status_code == 200

        # 3rd review call hits daily cap (2) -> 429 with real cap number
        r_cap = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14", "redo": True})
        assert r_cap.status_code == 429
        assert r_cap.json()["detail"] == "You've used today's 2 reviews. You can ask for more tomorrow."

        # Cross local midnight in Honolulu (2026-12-15 10:05 UTC = 00:05 local) -> resets!
        clock_state["now"] = datetime(2026, 12, 15, 10, 5, tzinfo=timezone.utc)
        assert (await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14", "redo": True})).status_code == 200
    finally:
        app.dependency_overrides.pop(meals_get_ai_provider, None)
        app.dependency_overrides.pop(get_review_rate_limiter, None)
        app.dependency_overrides.pop(get_estimate_rate_limiter, None)


@pytest.mark.asyncio
async def test_unconfigured_provider_returns_503_without_using_cap(
    client, fake_db, clock_state, ai_stub, monkeypatch
):
    monkeypatch.setattr("backend.services.dates.utc_now", lambda: clock_state["now"])
    monkeypatch.setattr("backend.routers.reviews.utc_now", lambda: clock_state["now"])
    limiter = EstimateRateLimiter(
        daily_cap=1,
        per_minute=None,
        daily_message="You've used today's {daily_cap} reviews. You can ask for more tomorrow.",
        clock=lambda: clock_state["now"],
    )
    ai_stub.is_configured = False
    app.dependency_overrides[meals_get_ai_provider] = lambda: ai_stub
    app.dependency_overrides[get_review_rate_limiter] = lambda: limiter
    try:
        fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
        fake_db.tables["meals"] = [
            {"id": "m1", "user_id": "user-a", "name": "Oats", "calories": 300, "protein_g": 10, "carbs_g": 50, "fat_g": 5, "meal_type": "breakfast", "date": "2026-12-14", "source": "manual"}
        ]
        res = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})
        assert res.status_code == 503
        assert res.json()["detail"] == "Reviews aren't available right now. Please try again later."
        assert len(ai_stub.calls) == 0

        # Cap was NOT consumed
        ai_stub.is_configured = True
        ai_stub.response = {"summary": "300 kcal.", "went_well": [], "try_next": []}
        assert (await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})).status_code == 201
    finally:
        app.dependency_overrides.pop(meals_get_ai_provider, None)
        app.dependency_overrides.pop(get_review_rate_limiter, None)


# --- Bad model answers & item dropping ---

@pytest.mark.asyncio
@pytest.mark.parametrize(
    "bad_output",
    [
        {"went_well": [], "try_next": []},  # missing summary
        {"summary": "Ok", "try_next": []},  # missing went_well
        {"summary": "Ok", "went_well": []},  # missing try_next
        {"summary": "   ", "went_well": [], "try_next": []},  # blank summary
        {"summary": "x" * 601, "went_well": [], "try_next": []},  # summary too long
        {"summary": 123, "went_well": [], "try_next": []},  # wrong type
        {"summary": "Ok", "went_well": "not a list", "try_next": []},  # wrong type
        {"summary": "Ok", "went_well": ["a", "b", "c", "d"], "try_next": []},  # >3 items
        {"summary": "Ok", "went_well": ["x" * 241], "try_next": []},  # item too long
        {"summary": "Ok", "went_well": [123], "try_next": []},  # wrong item type
        {"summary": "Ok", "went_well": ["   "], "try_next": []},  # blank item
        {"summary": "You slept 8 hours after eating 300 kcal.", "went_well": [], "try_next": []},  # unknown number in summary
    ],
)
async def test_bad_model_answers_return_503(
    client, fake_db, review_overrides, ai_stub, bad_output
):
    fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
    fake_db.tables["meals"] = [
        {"id": "m1", "user_id": "user-a", "name": "Oats", "calories": 300, "protein_g": 10, "carbs_g": 50, "fat_g": 5, "meal_type": "breakfast", "date": "2026-12-14", "source": "manual"}
    ]
    ai_stub.response = bad_output
    res = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})
    assert res.status_code == 503
    assert res.json()["detail"] == "Reviews aren't available right now. Please try again later."


@pytest.mark.asyncio
async def test_unknown_number_in_item_is_dropped_and_logs_count(
    client, fake_db, review_overrides, ai_stub, caplog
):
    fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
    fake_db.tables["meals"] = [
        {"id": "m1", "user_id": "user-a", "name": "Oats", "calories": 300, "protein_g": 10, "carbs_g": 50, "fat_g": 5, "meal_type": "breakfast", "date": "2026-12-14", "source": "manual"}
    ]
    ai_stub.response = {
        "summary": "You logged 300 kcal.",
        "went_well": ["Good protein at 10 g.", "You hit 99 g of fiber."],  # 99 unknown -> dropped
        "try_next": ["Add 500 ml water."],  # 500 unknown -> dropped, leaving Try next empty
    }
    with caplog.at_level(logging.INFO):
        res = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})

    assert res.status_code == 201
    assert res.json()["review_text"] == (
        "You logged 300 kcal.\n\n"
        "What went well\n"
        "• Good protein at 10 g."
    )
    assert "dropped=2" in caplog.text


# --- Fake column contract & extra isolation/target cases ---


@pytest.mark.asyncio
async def test_post_reviews_isolates_users_and_handles_over_target_and_no_targets(
    client, fake_db, as_user, review_overrides, ai_stub
):
    fake_db.tables["profiles"] = [
        {
            "id": "user-a",
            "timezone": "UTC",
            "goal": "maintenance",
            "daily_calorie_target": 2000,
            "daily_protein_target_g": 150,
            "daily_carbs_target_g": 200,
            "daily_fat_target_g": 65,
        },
        {"id": "user-b", "timezone": "UTC"},
    ]
    fake_db.tables["meals"] = [
        {"id": "ma", "user_id": "user-a", "name": "Feast", "calories": 2300, "protein_g": 160, "carbs_g": 220, "fat_g": 70, "meal_type": "dinner", "date": "2026-12-14", "source": "text"},
        {"id": "mb", "user_id": "user-b", "name": "Toast", "calories": 250, "protein_g": 8, "carbs_g": 40, "fat_g": 5, "meal_type": "breakfast", "date": "2026-12-14", "source": "manual"},
    ]

    ai_stub.response = {"summary": "You logged 2300 kcal.", "went_well": [], "try_next": []}
    ra = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})
    assert ra.status_code == 201
    snap_a = json.loads(ai_stub.calls[0]["text"])
    assert snap_a["goal"] == "Stay where I am"
    assert snap_a["targets"] == {
        "calories": {"target": 2000, "left": None, "over": 300},
        "protein_g": {"target": 150, "left": None, "over": 10},
        "carbs_g": {"target": 200, "left": None, "over": 20},
        "fat_g": {"target": 65, "left": None, "over": 5},
    }

    # User B generates their own review on the same date without touching User A's row
    as_user("user-b")
    ai_stub.response = {"summary": "You logged 250 kcal.", "went_well": [], "try_next": []}
    rb = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})
    assert rb.status_code == 201
    assert rb.json()["id"] != ra.json()["id"]
    snap_b = json.loads(ai_stub.calls[1]["text"])
    assert snap_b["goal"] is None
    assert snap_b["targets"] is None
    assert len(fake_db.tables["ai_reviews"]) == 2


def test_fake_ai_reviews_rejects_unknown_column(fake_db):
    with pytest.raises(APIError) as exc:
        fake_db.table("ai_reviews").insert({
            "id": str(uuid.uuid4()),
            "user_id": "user-a",
            "review_type": "daily_meal",
            "date": "2026-12-14",
            "content": "legacy column name",
        })
    assert exc.value.code == "PGRST204"


# --- Batch 4 review: friendly ordinary sentences, sentence dropping, >1000 history ---


@pytest.mark.asyncio
async def test_daily_workout_friendly_ordinary_sentences_pass_untouched(
    client, fake_db, review_overrides, ai_stub, caplog
):
    fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
    fake_db.tables["workout_sessions"] = [
        {
            "id": "sess-1",
            "user_id": "user-a",
            "routine_id": None,
            "start_time": "2026-12-14T08:00:00+00:00",
            "end_time": "2026-12-14T08:42:00+00:00",
            "status": "completed",
            "local_date": "2026-12-14",
        }
    ]
    fake_db.tables["workout_sets_logged"] = [
        {"id": "s1", "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex1", "exercise_name": "Squat", "set_number": 1, "reps": 5, "weight_kg": 80.0, "completed": True, "logged_at": "2026-12-14T08:05:00+00:00"},
        {"id": "s2", "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex2", "exercise_name": "Bench", "set_number": 1, "reps": 5, "weight_kg": 60.0, "completed": True, "logged_at": "2026-12-14T08:15:00+00:00"},
        {"id": "s3", "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex3", "exercise_name": "Row", "set_number": 1, "reps": 5, "weight_kg": 55.0, "completed": True, "logged_at": "2026-12-14T08:25:00+00:00"},
        {"id": "s4", "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex4", "exercise_name": "Curl", "set_number": 1, "reps": 5, "weight_kg": 25.0, "completed": True, "logged_at": "2026-12-14T08:35:00+00:00"},
    ]
    fake_db.tables["workout_feedback"] = [
        {"id": "fb1", "user_id": "user-a", "session_id": "sess-1", "rpe": 7, "rpe_descriptor": "Hard"},
    ]
    fake_db.tables["cardio_sessions"] = [
        {"id": "c1", "user_id": "user-a", "activity_type": "walking", "intensity": "low", "duration_minutes": 15, "date": "2026-12-14", "created_at": "2026-12-14T12:00:00+00:00"},
        {"id": "c2", "user_id": "user-a", "activity_type": "cycling", "intensity": "moderate", "duration_minutes": 20, "date": "2026-12-14", "created_at": "2026-12-14T18:00:00+00:00"},
    ]
    ai_stub.response = {
        "summary": (
            "You did 4 exercises for 42 min with an effort of 7 out of 10, "
            "plus 2 cardio sessions totaling 35 min."
        ),
        "went_well": ["All 4 exercises were logged cleanly."],
        "try_next": ["Keep logging your effort rating out of 10."],
    }

    with caplog.at_level(logging.INFO):
        res = await client.post("/api/reviews", json={"review_type": "daily_workout", "date": "2026-12-14"})

    assert res.status_code == 201
    assert "dropped=0" in caplog.text
    assert res.json()["review_text"] == (
        "You did 4 exercises for 42 min with an effort of 7 out of 10, "
        "plus 2 cardio sessions totaling 35 min.\n\n"
        "What went well\n"
        "• All 4 exercises were logged cleanly.\n\n"
        "Try next\n"
        "• Keep logging your effort rating out of 10."
    )


@pytest.mark.asyncio
async def test_daily_meal_friendly_ordinary_sentences_pass_untouched(
    client, fake_db, review_overrides, ai_stub, caplog
):
    fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC", "daily_calorie_target": 1800}]
    fake_db.tables["meals"] = [
        {"id": "m1", "user_id": "user-a", "name": "Oats", "calories": 400, "protein_g": 20, "carbs_g": 60, "fat_g": 8, "meal_type": "breakfast", "date": "2026-12-14", "source": "manual"},
        {"id": "m2", "user_id": "user-a", "name": "Chicken", "calories": 600, "protein_g": 50, "carbs_g": 50, "fat_g": 15, "meal_type": "lunch", "date": "2026-12-14", "source": "manual"},
        {"id": "m3", "user_id": "user-a", "name": "Yogurt", "calories": 200, "protein_g": 18, "carbs_g": 20, "fat_g": 4, "meal_type": "snack", "date": "2026-12-14", "source": "manual"},
    ]
    ai_stub.response = {
        "summary": "You logged 3 meals totaling 1200 kcal, leaving 600 kcal under your 1800 kcal target.",
        "went_well": ["3 meals gave you 88 g protein."],
        "try_next": ["Keep logging every meal."],
    }

    with caplog.at_level(logging.INFO):
        res = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})

    assert res.status_code == 201
    assert "dropped=0" in caplog.text
    assert res.json()["review_text"] == (
        "You logged 3 meals totaling 1200 kcal, leaving 600 kcal under your 1800 kcal target.\n\n"
        "What went well\n"
        "• 3 meals gave you 88 g protein.\n\n"
        "Try next\n"
        "• Keep logging every meal."
    )


@pytest.mark.asyncio
async def test_weekly_friendly_ordinary_sentences_pass_untouched(
    client, fake_db, review_overrides, ai_stub, caplog
):
    fake_db.tables["profiles"] = [
        {
            "id": "user-a",
            "timezone": "UTC",
            "daily_calorie_target": 2600,
            "daily_protein_target_g": 160,
        }
    ]
    fake_db.tables["workout_sessions"] = [
        {"id": "w1", "user_id": "user-a", "start_time": "2026-12-09T10:00:00+00:00", "end_time": "2026-12-09T10:45:00+00:00", "status": "completed", "local_date": "2026-12-09"},
    ]
    fake_db.tables["workout_sets_logged"] = [
        {"id": "ws1", "user_id": "user-a", "session_id": "w1", "exercise_id": "e1", "exercise_name": "Squat", "set_number": 1, "reps": 4, "weight_kg": 100.0, "completed": True},
    ]
    fake_db.tables["workout_feedback"] = [
        {"id": "wf1", "user_id": "user-a", "session_id": "w1", "rpe": 8, "rpe_descriptor": "Hard"},
    ]
    fake_db.tables["meals"] = [
        {"id": "wm1", "user_id": "user-a", "name": "Meal 1", "calories": 2000, "protein_g": 130.0, "date": "2026-12-09"},
        {"id": "wm2", "user_id": "user-a", "name": "Meal 2", "calories": 2200, "protein_g": 150.0, "date": "2026-12-14"},
    ]
    ai_stub.response = {
        "summary": (
            "In the last 7 days you trained 1 day with effort 8 out of 10, "
            "and averaged 2100 kcal (500 kcal under your 2600 kcal target)."
        ),
        "went_well": ["Your average protein was 140 g, just 20 g under your 160 g target."],
        "try_next": ["Log meals on the 5 days without meal entries."],
    }

    with caplog.at_level(logging.INFO):
        res = await client.post("/api/reviews", json={"review_type": "weekly", "date": "2026-12-14"})

    assert res.status_code == 201
    assert "dropped=0" in caplog.text
    assert res.json()["review_text"] == (
        "In the last 7 days you trained 1 day with effort 8 out of 10, "
        "and averaged 2100 kcal (500 kcal under your 2600 kcal target).\n\n"
        "What went well\n"
        "• Your average protein was 140 g, just 20 g under your 160 g target.\n\n"
        "Try next\n"
        "• Log meals on the 5 days without meal entries."
    )


@pytest.mark.asyncio
async def test_summary_drops_only_bad_sentence_and_keeps_decimal_sentence(
    client, fake_db, review_overrides, ai_stub, caplog
):
    _seed_workout_day(fake_db, "user-a")
    ai_stub.response = {
        "summary": "Bench Press hit 82.5 kg across 2 sets. You slept 9 hours! Great work on 5x5 Row.",
        "went_well": ["Steady 82.5 kg top weight."],
        "try_next": [],
    }

    with caplog.at_level(logging.INFO):
        res = await client.post("/api/reviews", json={"review_type": "daily_workout", "date": "2026-12-14"})

    assert res.status_code == 201
    assert "dropped=1" in caplog.text
    assert res.json()["review_text"] == (
        "Bench Press hit 82.5 kg across 2 sets. Great work on 5x5 Row.\n\n"
        "What went well\n"
        "• Steady 82.5 kg top weight."
    )
    assert "9 hours" not in fake_db.tables["ai_reviews"][0]["review_text"]


@pytest.mark.asyncio
async def test_summary_all_sentences_bad_returns_503_and_keeps_old_review(
    client, fake_db, review_overrides, ai_stub
):
    fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
    fake_db.tables["meals"] = [
        {"id": "m1", "user_id": "user-a", "name": "Oats", "calories": 300, "protein_g": 10, "carbs_g": 50, "fat_g": 5, "meal_type": "breakfast", "date": "2026-12-14", "source": "manual"}
    ]
    ai_stub.response = {"summary": "First good review at 300 kcal.", "went_well": [], "try_next": []}
    first = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14"})
    assert first.status_code == 201

    ai_stub.response = {
        "summary": "You slept 9 hours. You drank 400 ml of water! Heart rate was 65 bpm?",
        "went_well": ["Good 10 g protein."],
        "try_next": [],
    }
    redo = await client.post("/api/reviews", json={"review_type": "daily_meal", "date": "2026-12-14", "redo": True})
    assert redo.status_code == 503
    assert redo.json()["detail"] == "Reviews aren't available right now. Please try again later."
    assert len(fake_db.tables["ai_reviews"]) == 1
    assert fake_db.tables["ai_reviews"][0]["review_text"] == "First good review at 300 kcal."


@pytest.mark.asyncio
async def test_daily_workout_last_time_with_over_1000_older_sets(
    client, fake_db, review_overrides, ai_stub
):
    fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
    fake_db.tables["exercises"] = [
        {"id": "ex-bench", "user_id": "user-a", "name": "Bench Press", "name_key": "bench press", "muscle_group": "chest"},
    ]

    base_day = datetime(2023, 1, 1, 9, 0, tzinfo=timezone.utc)
    sessions: list[dict] = []
    sets: list[dict] = []
    # Insert 1,050 older completed sessions/sets BEFORE the newest previous session and today.
    for i in range(1050):
        dt = base_day + timedelta(days=i)
        sid = f"old-sess-{i:04d}"
        sessions.append(
            {
                "id": sid,
                "user_id": "user-a",
                "routine_id": None,
                "start_time": dt.isoformat(),
                "end_time": (dt + timedelta(minutes=30)).isoformat(),
                "status": "completed",
                "local_date": dt.date().isoformat(),
            }
        )
        sets.append(
            {
                "id": f"old-set-{i:04d}",
                "user_id": "user-a",
                "session_id": sid,
                "exercise_id": "ex-bench",
                "exercise_name": "Bench Press",
                "set_number": 1,
                "reps": 5,
                "weight_kg": 50.0,
                "completed": True,
                "logged_at": (dt + timedelta(minutes=5)).isoformat(),
            }
        )

    # Newest previous session (2026-12-10, 4 days before 2026-12-14)
    sessions.append(
        {
            "id": "recent-prev",
            "user_id": "user-a",
            "routine_id": None,
            "start_time": "2026-12-10T10:00:00+00:00",
            "end_time": "2026-12-10T10:40:00+00:00",
            "status": "completed",
            "local_date": "2026-12-10",
        }
    )
    sets.append(
        {
            "id": "recent-prev-set",
            "user_id": "user-a",
            "session_id": "recent-prev",
            "exercise_id": "ex-bench",
            "exercise_name": "Bench Press",
            "set_number": 1,
            "reps": 8,
            "weight_kg": 92.5,
            "completed": True,
            "logged_at": "2026-12-10T10:10:00+00:00",
        }
    )

    # Today's session (2026-12-14)
    sessions.append(
        {
            "id": "today-sess",
            "user_id": "user-a",
            "routine_id": None,
            "start_time": "2026-12-14T10:00:00+00:00",
            "end_time": "2026-12-14T10:35:00+00:00",
            "status": "completed",
            "local_date": "2026-12-14",
        }
    )
    sets.append(
        {
            "id": "today-set",
            "user_id": "user-a",
            "session_id": "today-sess",
            "exercise_id": "ex-bench",
            "exercise_name": "Bench Press",
            "set_number": 1,
            "reps": 8,
            "weight_kg": 95.0,
            "completed": True,
            "logged_at": "2026-12-14T10:10:00+00:00",
        }
    )

    fake_db.tables["workout_sessions"] = sessions
    fake_db.tables["workout_sets_logged"] = sets
    ai_stub.response = {"summary": "Bench Press hit 95 kg.", "went_well": [], "try_next": []}

    res = await client.post("/api/reviews", json={"review_type": "daily_workout", "date": "2026-12-14"})
    assert res.status_code == 201
    sent = json.loads(ai_stub.calls[0]["text"])
    last_time = sent["sessions"][0]["exercises"][0]["last_time"]
    assert last_time == {
        "days_before": 4,
        "sets": [{"reps": 8, "weight_kg": 92.5}],
        "heaviest_weight_kg": 92.5,
        "total_lifted_kg": 740,
        "heaviest_weight_diff_kg": 2.5,
        "total_lifted_diff_kg": 20,
    }


@pytest.mark.asyncio
async def test_daily_workout_last_time_with_over_1000_older_sets_in_fewer_sessions(
    client, fake_db, review_overrides, ai_stub
):
    fake_db.tables["profiles"] = [{"id": "user-a", "timezone": "UTC"}]
    fake_db.tables["exercises"] = [
        {"id": "ex-bench", "user_id": "user-a", "name": "Bench Press", "name_key": "bench press", "muscle_group": "chest"},
    ]

    base_day = datetime(2024, 1, 1, 9, 0, tzinfo=timezone.utc)
    sessions: list[dict] = []
    sets: list[dict] = []
    # 200 older sessions x 6 sets = 1,200 older sets inserted before the newest previous session.
    for i in range(200):
        dt = base_day + timedelta(days=i)
        sid = f"old-s-{i:03d}"
        sessions.append(
            {
                "id": sid,
                "user_id": "user-a",
                "routine_id": None,
                "start_time": dt.isoformat(),
                "end_time": (dt + timedelta(minutes=30)).isoformat(),
                "status": "completed",
                "local_date": dt.date().isoformat(),
            }
        )
        for set_num in range(1, 7):
            sets.append(
                {
                    "id": f"old-st-{i:03d}-{set_num}",
                    "user_id": "user-a",
                    "session_id": sid,
                    "exercise_id": "ex-bench",
                    "exercise_name": "Bench Press",
                    "set_number": set_num,
                    "reps": 5,
                    "weight_kg": 50.0,
                    "completed": True,
                    "logged_at": (dt + timedelta(minutes=set_num)).isoformat(),
                }
            )

    sessions.extend(
        [
            {
                "id": "recent-prev",
                "user_id": "user-a",
                "routine_id": None,
                "start_time": "2026-12-10T10:00:00+00:00",
                "end_time": "2026-12-10T10:40:00+00:00",
                "status": "completed",
                "local_date": "2026-12-10",
            },
            {
                "id": "today-sess",
                "user_id": "user-a",
                "routine_id": None,
                "start_time": "2026-12-14T10:00:00+00:00",
                "end_time": "2026-12-14T10:35:00+00:00",
                "status": "completed",
                "local_date": "2026-12-14",
            },
        ]
    )
    sets.extend(
        [
            {
                "id": "recent-prev-set",
                "user_id": "user-a",
                "session_id": "recent-prev",
                "exercise_id": "ex-bench",
                "exercise_name": "Bench Press",
                "set_number": 1,
                "reps": 8,
                "weight_kg": 92.5,
                "completed": True,
                "logged_at": "2026-12-10T10:10:00+00:00",
            },
            {
                "id": "today-set",
                "user_id": "user-a",
                "session_id": "today-sess",
                "exercise_id": "ex-bench",
                "exercise_name": "Bench Press",
                "set_number": 1,
                "reps": 8,
                "weight_kg": 95.0,
                "completed": True,
                "logged_at": "2026-12-14T10:10:00+00:00",
            },
        ]
    )

    fake_db.tables["workout_sessions"] = sessions
    fake_db.tables["workout_sets_logged"] = sets
    ai_stub.response = {"summary": "Bench Press hit 95 kg.", "went_well": [], "try_next": []}

    res = await client.post("/api/reviews", json={"review_type": "daily_workout", "date": "2026-12-14"})
    assert res.status_code == 201
    sent = json.loads(ai_stub.calls[0]["text"])
    assert sent["sessions"][0]["exercises"][0]["last_time"]["days_before"] == 4
    assert sent["sessions"][0]["exercises"][0]["last_time"]["heaviest_weight_kg"] == 92.5


@pytest.mark.asyncio
async def test_reviews_quota_requires_auth_401():
    saved = dict(app.dependency_overrides)
    app.dependency_overrides.clear()
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as ac:
            res = await ac.get("/api/reviews/quota")
        assert res.status_code == 401
    finally:
        app.dependency_overrides.update(saved)


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "tz, before_utc, after_utc",
    [
        # Kolkata: 2026-12-22 23:59 -> 2026-12-23 00:01
        (
            "Asia/Kolkata",
            datetime(2026, 12, 22, 18, 29, tzinfo=timezone.utc),
            datetime(2026, 12, 22, 18, 31, tzinfo=timezone.utc),
        ),
        # LA: 2026-12-22 23:59 PST -> 2026-12-23 00:01 PST
        (
            "America/Los_Angeles",
            datetime(2026, 12, 23, 7, 59, tzinfo=timezone.utc),
            datetime(2026, 12, 23, 8, 1, tzinfo=timezone.utc),
        ),
    ],
)
async def test_reviews_quota_reads_without_consuming_and_resets_at_local_midnight(
    client, fake_db, review_overrides, clock_state, as_user, tz, before_utc, after_utc
):
    fake_db.table("profiles").insert([
        {"id": "user-a", "email": "a@example.com", "timezone": tz},
        {"id": "user-b", "email": "b@example.com", "timezone": tz},
    ])
    clock_state["now"] = before_utc
    limiter = review_overrides

    # Fresh user has full quota; reading twice does not consume
    r1 = await client.get("/api/reviews/quota")
    r2 = await client.get("/api/reviews/quota")
    assert r1.status_code == 200
    assert r1.json() == {"daily_limit": 10, "remaining": 10}
    assert r2.json() == {"daily_limit": 10, "remaining": 10}

    # Reserve 3 reviews for user-a
    for _ in range(3):
        limiter.check_and_reserve("user-a", tz)

    r3 = await client.get("/api/reviews/quota")
    assert r3.json() == {"daily_limit": 10, "remaining": 7}

    # Another user is unaffected
    as_user("user-b")
    rb = await client.get("/api/reviews/quota")
    assert rb.json() == {"daily_limit": 10, "remaining": 10}
    as_user("user-a")

    # Cross midnight -> resets to full limit without reserving
    clock_state["now"] = after_utc
    r_after = await client.get("/api/reviews/quota")
    assert r_after.json() == {"daily_limit": 10, "remaining": 10}
