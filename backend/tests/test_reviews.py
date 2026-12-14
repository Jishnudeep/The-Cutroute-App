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
                    "sets": 1,
                    "total_lifted_kg": 600,
                },
            },
        ],
        "totals": {
            "sessions": 2,
            "minutes": 65,
            "sets": 4,
            "total_lifted_kg": 2200,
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
        "averages": {
            "calories": 1000,
            "protein_g": 72.5,
            "steps": 9000,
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
