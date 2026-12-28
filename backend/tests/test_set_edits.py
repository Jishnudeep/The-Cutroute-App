import pytest


async def _seed_user_exercise_and_session(
    fake_db,
    *,
    user_id: str = "user-a",
    exercise_id: str = "ex-bench",
    exercise_name: str = "Bench Press",
    muscle_group: str = "chest",
    session_id: str = "sess-1",
    status: str = "in_progress",
):
    fake_db.table("profiles").upsert(
        {"id": user_id, "email": f"{user_id}@example.com", "timezone": "UTC"},
        on_conflict="id",
    )
    fake_db.table("exercises").insert({
        "id": exercise_id,
        "user_id": user_id,
        "name": exercise_name,
        "name_key": exercise_name.lower(),
        "muscle_group": muscle_group,
    })
    fake_db.table("workout_sessions").insert({
        "id": session_id,
        "user_id": user_id,
        "client_id": f"cid-{session_id}",
        "start_time": "2026-03-01T10:00:00+00:00",
        "end_time": "2026-03-01T11:00:00+00:00" if status == "completed" else None,
        "status": status,
        "local_date": "2026-03-01",
    })


def _seed_set(
    fake_db,
    *,
    set_id: str,
    session_id: str = "sess-1",
    user_id: str = "user-a",
    exercise_id: str = "ex-bench",
    exercise_name: str = "Bench Press",
    set_number: int = 1,
    reps: int = 8,
    weight_kg: float = 80.0,
    rest_seconds: int | None = 90,
    completed: bool = True,
    client_id: str | None = None,
    logged_at: str = "2026-03-01T10:05:00+00:00",
):
    fake_db.table("workout_sets_logged").insert({
        "id": set_id,
        "user_id": user_id,
        "session_id": session_id,
        "exercise_id": exercise_id,
        "exercise_name": exercise_name,
        "set_number": set_number,
        "reps": reps,
        "weight_kg": weight_kg,
        "rest_seconds": rest_seconds,
        "completed": completed,
        "client_id": client_id or f"cid-{set_id}",
        "logged_at": logged_at,
    })


def _get_set_row(fake_db, set_id: str) -> dict | None:
    for row in fake_db.tables.get("workout_sets_logged", []):
        if row.get("id") == set_id:
            return row
    return None


@pytest.mark.asyncio
async def test_patch_set_reps_only_keeps_other_fields(client, fake_db):
    await _seed_user_exercise_and_session(fake_db)
    _seed_set(
        fake_db,
        set_id="set-1",
        set_number=2,
        reps=8,
        weight_kg=82.5,
        rest_seconds=120,
        completed=True,
        client_id="cid-orig",
        logged_at="2026-03-01T10:07:00+00:00",
    )

    res = await client.patch("/api/workouts/sess-1/sets/set-1", json={"reps": 10})
    assert res.status_code == 200
    body = res.json()
    assert body["id"] == "set-1"
    assert body["reps"] == 10
    assert body["weight_kg"] == 82.5
    assert body["set_number"] == 2
    assert body["client_id"] == "cid-orig"
    assert body["exercise_id"] == "ex-bench"
    assert body["exercise_name"] == "Bench Press"
    assert body["logged_at"] == "2026-03-01T10:07:00+00:00"
    assert body["rest_seconds"] == 120
    assert body["completed"] is True
    assert body["session_id"] == "sess-1"
    assert body["user_id"] == "user-a"

    stored = _get_set_row(fake_db, "set-1")
    assert stored["reps"] == 10
    assert stored["weight_kg"] == 82.5


@pytest.mark.asyncio
async def test_patch_set_weight_only_and_both_and_null_beside_value(client, fake_db):
    await _seed_user_exercise_and_session(fake_db)
    _seed_set(fake_db, set_id="set-1", reps=8, weight_kg=80.0)

    res_weight = await client.patch("/api/workouts/sess-1/sets/set-1", json={"weight_kg": 85.0})
    assert res_weight.status_code == 200
    assert res_weight.json()["reps"] == 8
    assert res_weight.json()["weight_kg"] == 85.0

    res_both = await client.patch(
        "/api/workouts/sess-1/sets/set-1",
        json={"reps": 6, "weight_kg": 90.5},
    )
    assert res_both.status_code == 200
    assert res_both.json()["reps"] == 6
    assert res_both.json()["weight_kg"] == 90.5

    res_reps_null_weight = await client.patch(
        "/api/workouts/sess-1/sets/set-1",
        json={"reps": 7, "weight_kg": None},
    )
    assert res_reps_null_weight.status_code == 200
    assert res_reps_null_weight.json()["reps"] == 7
    assert res_reps_null_weight.json()["weight_kg"] == 90.5

    res_null_reps_weight = await client.patch(
        "/api/workouts/sess-1/sets/set-1",
        json={"reps": None, "weight_kg": 92.5},
    )
    assert res_null_reps_weight.status_code == 200
    assert res_null_reps_weight.json()["reps"] == 7
    assert res_null_reps_weight.json()["weight_kg"] == 92.5


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "payload",
    [
        {},
        {"reps": None},
        {"weight_kg": None},
        {"reps": None, "weight_kg": None},
        {"reps": -1},
        {"reps": 101},
        {"weight_kg": -1},
        {"weight_kg": 1000.5},
    ],
)
async def test_patch_set_validation_errors_return_422_and_change_nothing(client, fake_db, payload):
    await _seed_user_exercise_and_session(fake_db)
    _seed_set(fake_db, set_id="set-1", reps=8, weight_kg=80.0)

    res = await client.patch("/api/workouts/sess-1/sets/set-1", json=payload)
    assert res.status_code == 422

    stored = _get_set_row(fake_db, "set-1")
    assert stored["reps"] == 8
    assert stored["weight_kg"] == 80.0


@pytest.mark.asyncio
async def test_patch_set_allowed_on_completed_and_409_on_cancelled(client, fake_db):
    await _seed_user_exercise_and_session(fake_db, session_id="sess-done", status="completed")
    _seed_set(fake_db, set_id="set-done", session_id="sess-done", reps=5, weight_kg=100.0)

    res_done = await client.patch(
        "/api/workouts/sess-done/sets/set-done",
        json={"reps": 6, "weight_kg": 102.5},
    )
    assert res_done.status_code == 200
    assert res_done.json()["reps"] == 6
    assert res_done.json()["weight_kg"] == 102.5

    fake_db.table("workout_sessions").insert({
        "id": "sess-cancelled",
        "user_id": "user-a",
        "client_id": "cid-sess-cancelled",
        "start_time": "2026-03-01T10:00:00+00:00",
        "status": "cancelled",
        "local_date": "2026-03-01",
    })
    _seed_set(fake_db, set_id="set-cancelled", session_id="sess-cancelled", reps=5, weight_kg=100.0)

    res_cancelled = await client.patch(
        "/api/workouts/sess-cancelled/sets/set-cancelled",
        json={"reps": 10},
    )
    assert res_cancelled.status_code == 409
    assert (
        res_cancelled.json()["detail"]
        == "This workout was cancelled, so its sets can't be changed"
    )
    assert _get_set_row(fake_db, "set-cancelled")["reps"] == 5


@pytest.mark.asyncio
async def test_patch_set_404_ownership_and_mismatch_cases(client, fake_db, as_user):
    await _seed_user_exercise_and_session(fake_db, user_id="user-a", session_id="sess-a1")
    fake_db.table("workout_sessions").insert({
        "id": "sess-a2",
        "user_id": "user-a",
        "client_id": "cid-sess-a2",
        "start_time": "2026-03-02T10:00:00+00:00",
        "status": "in_progress",
        "local_date": "2026-03-02",
    })
    _seed_set(fake_db, set_id="set-a1", user_id="user-a", session_id="sess-a1", reps=8, weight_kg=60.0)
    _seed_set(fake_db, set_id="set-a2", user_id="user-a", session_id="sess-a2", reps=10, weight_kg=65.0)

    await _seed_user_exercise_and_session(
        fake_db,
        user_id="user-b",
        exercise_id="ex-b",
        session_id="sess-b1",
    )
    _seed_set(
        fake_db,
        set_id="set-b1",
        user_id="user-b",
        exercise_id="ex-b",
        session_id="sess-b1",
        reps=12,
        weight_kg=40.0,
    )

    as_user("user-a")
    # Another user's workout
    r_other_sess = await client.patch("/api/workouts/sess-b1/sets/set-b1", json={"reps": 1})
    assert r_other_sess.status_code == 404
    assert r_other_sess.json()["detail"] == "Workout not found"
    # Another user's set reached through own workout id
    r_other_set = await client.patch("/api/workouts/sess-a1/sets/set-b1", json={"reps": 1})
    assert r_other_set.status_code == 404
    assert r_other_set.json()["detail"] == "Set not found"
    # Set belonging to own other workout
    r_wrong_sess = await client.patch("/api/workouts/sess-a1/sets/set-a2", json={"reps": 1})
    assert r_wrong_sess.status_code == 404
    assert r_wrong_sess.json()["detail"] == "Set not found"
    # Unknown set
    r_unknown = await client.patch("/api/workouts/sess-a1/sets/no-such-set", json={"reps": 1})
    assert r_unknown.status_code == 404
    assert r_unknown.json()["detail"] == "Set not found"

    assert _get_set_row(fake_db, "set-b1")["reps"] == 12
    assert _get_set_row(fake_db, "set-a2")["reps"] == 10
    assert _get_set_row(fake_db, "set-a1")["reps"] == 8


@pytest.mark.asyncio
async def test_delete_set_middle_first_last_and_writes_only_changed_in_order(
    client, fake_db, monkeypatch
):
    await _seed_user_exercise_and_session(fake_db)
    _seed_set(fake_db, set_id="s1", set_number=1, reps=10, logged_at="2026-03-01T10:01:00+00:00")
    _seed_set(fake_db, set_id="s2", set_number=2, reps=9, logged_at="2026-03-01T10:02:00+00:00")
    _seed_set(fake_db, set_id="s3", set_number=3, reps=8, logged_at="2026-03-01T10:03:00+00:00")
    _seed_set(fake_db, set_id="s4", set_number=4, reps=7, logged_at="2026-03-01T10:04:00+00:00")

    updated_writes: list[tuple[str, int]] = []
    orig_table = fake_db.table

    class UpdateSpyQuery:
        def __init__(self, inner):
            self._inner = inner
            self._update_val = None
            self._eq_id = None

        def __getattr__(self, name):
            return getattr(self._inner, name)

        def update(self, values):
            self._update_val = dict(values)
            self._inner.update(values)
            return self

        def eq(self, col, val):
            if col == "id":
                self._eq_id = val
            self._inner.eq(col, val)
            return self

        async def execute(self):
            if self._update_val is not None and "set_number" in self._update_val:
                updated_writes.append((self._eq_id, self._update_val["set_number"]))
            return await self._inner.execute()

    monkeypatch.setattr(
        fake_db,
        "table",
        lambda name: UpdateSpyQuery(orig_table(name)) if name == "workout_sets_logged" else orig_table(name),
    )

    # Delete middle (s2) -> remaining s1(1, reps=10), s3(2, reps=8), s4(3, reps=7)
    res_mid = await client.delete("/api/workouts/sess-1/sets/s2")
    assert res_mid.status_code == 200
    rows_mid = res_mid.json()
    assert [(r["id"], r["set_number"], r["reps"]) for r in rows_mid] == [
        ("s1", 1, 10),
        ("s3", 2, 8),
        ("s4", 3, 7),
    ]
    assert updated_writes == [("s3", 2), ("s4", 3)]

    # Delete first (s1) -> remaining s3(1, reps=8), s4(2, reps=7)
    updated_writes.clear()
    res_first = await client.delete("/api/workouts/sess-1/sets/s1")
    assert res_first.status_code == 200
    assert [(r["id"], r["set_number"], r["reps"]) for r in res_first.json()] == [
        ("s3", 1, 8),
        ("s4", 2, 7),
    ]
    assert updated_writes == [("s3", 1), ("s4", 2)]

    # Delete last (s4) -> remaining s3(1, reps=8), no update writes needed
    updated_writes.clear()
    res_last = await client.delete("/api/workouts/sess-1/sets/s4")
    assert res_last.status_code == 200
    assert [(r["id"], r["set_number"], r["reps"]) for r in res_last.json()] == [
        ("s3", 1, 8),
    ]
    assert updated_writes == []

    # Second delete of already-deleted set returns 404
    assert (await client.delete("/api/workouts/sess-1/sets/s4")).status_code == 404


@pytest.mark.asyncio
async def test_delete_only_set_returns_empty_list(client, fake_db):
    await _seed_user_exercise_and_session(fake_db)
    _seed_set(fake_db, set_id="only-set", set_number=1, reps=12)

    res = await client.delete("/api/workouts/sess-1/sets/only-set")
    assert res.status_code == 200
    assert res.json() == []
    assert _get_set_row(fake_db, "only-set") is None


@pytest.mark.asyncio
async def test_delete_renumbers_only_same_exercise_and_same_workout(client, fake_db):
    await _seed_user_exercise_and_session(fake_db, session_id="sess-1")
    fake_db.table("exercises").insert({
        "id": "ex-squat",
        "user_id": "user-a",
        "name": "Squat",
        "name_key": "squat",
        "muscle_group": "quads",
    })
    fake_db.table("workout_sessions").insert({
        "id": "sess-2",
        "user_id": "user-a",
        "client_id": "cid-sess-2",
        "start_time": "2026-03-02T10:00:00+00:00",
        "status": "in_progress",
        "local_date": "2026-03-02",
    })

    # Same exercise, same workout (sess-1, ex-bench)
    _seed_set(fake_db, set_id="b1", session_id="sess-1", exercise_id="ex-bench", set_number=1, reps=8)
    _seed_set(fake_db, set_id="b2", session_id="sess-1", exercise_id="ex-bench", set_number=2, reps=6)

    # Different exercise, same workout (sess-1, ex-squat)
    _seed_set(fake_db, set_id="q1", session_id="sess-1", exercise_id="ex-squat", exercise_name="Squat", set_number=1, reps=5)
    _seed_set(fake_db, set_id="q2", session_id="sess-1", exercise_id="ex-squat", exercise_name="Squat", set_number=3, reps=5)

    # Same exercise, different workout (sess-2, ex-bench)
    _seed_set(fake_db, set_id="ob1", session_id="sess-2", exercise_id="ex-bench", set_number=2, reps=10)
    _seed_set(fake_db, set_id="ob2", session_id="sess-2", exercise_id="ex-bench", set_number=4, reps=10)

    res = await client.delete("/api/workouts/sess-1/sets/b1")
    assert res.status_code == 200
    assert [(r["id"], r["set_number"]) for r in res.json()] == [("b2", 1)]

    # Untouched sets keep their original numbers
    assert _get_set_row(fake_db, "q1")["set_number"] == 1
    assert _get_set_row(fake_db, "q2")["set_number"] == 3
    assert _get_set_row(fake_db, "ob1")["set_number"] == 2
    assert _get_set_row(fake_db, "ob2")["set_number"] == 4


@pytest.mark.asyncio
async def test_delete_set_orders_ties_by_logged_at(client, fake_db):
    await _seed_user_exercise_and_session(fake_db)
    _seed_set(fake_db, set_id="s-del", set_number=1, reps=10, logged_at="2026-03-01T10:00:00+00:00")
    _seed_set(fake_db, set_id="s-late", set_number=2, reps=6, logged_at="2026-03-01T10:05:00+00:00")
    _seed_set(fake_db, set_id="s-early", set_number=2, reps=8, logged_at="2026-03-01T10:02:00+00:00")

    res = await client.delete("/api/workouts/sess-1/sets/s-del")
    assert res.status_code == 200
    assert [(r["id"], r["set_number"], r["reps"]) for r in res.json()] == [
        ("s-early", 1, 8),
        ("s-late", 2, 6),
    ]


@pytest.mark.asyncio
@pytest.mark.parametrize(
    ("status", "expected_detail"),
    [
        ("completed", "This workout is finished, so its sets can't be deleted"),
        ("cancelled", "This workout was cancelled, so its sets can't be deleted"),
    ],
)
async def test_delete_set_409_on_completed_and_cancelled_keeps_row(
    client, fake_db, status, expected_detail
):
    await _seed_user_exercise_and_session(fake_db, session_id="sess-locked", status=status)
    _seed_set(fake_db, set_id="set-locked", session_id="sess-locked", set_number=1, reps=5)

    res = await client.delete("/api/workouts/sess-locked/sets/set-locked")
    assert res.status_code == 409
    assert res.json()["detail"] == expected_detail
    assert _get_set_row(fake_db, "set-locked") is not None


@pytest.mark.asyncio
async def test_delete_set_404_ownership_and_mismatch_cases(client, fake_db, as_user):
    await _seed_user_exercise_and_session(fake_db, user_id="user-a", session_id="sess-a1")
    fake_db.table("workout_sessions").insert({
        "id": "sess-a2",
        "user_id": "user-a",
        "client_id": "cid-sess-a2",
        "start_time": "2026-03-02T10:00:00+00:00",
        "status": "in_progress",
        "local_date": "2026-03-02",
    })
    _seed_set(fake_db, set_id="set-a1", user_id="user-a", session_id="sess-a1")
    _seed_set(fake_db, set_id="set-a2", user_id="user-a", session_id="sess-a2")

    await _seed_user_exercise_and_session(
        fake_db,
        user_id="user-b",
        exercise_id="ex-b",
        session_id="sess-b1",
    )
    _seed_set(fake_db, set_id="set-b1", user_id="user-b", exercise_id="ex-b", session_id="sess-b1")

    as_user("user-a")
    r_other_sess = await client.delete("/api/workouts/sess-b1/sets/set-b1")
    assert r_other_sess.status_code == 404
    assert r_other_sess.json()["detail"] == "Workout not found"
    r_other_set = await client.delete("/api/workouts/sess-a1/sets/set-b1")
    assert r_other_set.status_code == 404
    assert r_other_set.json()["detail"] == "Set not found"
    r_wrong_sess = await client.delete("/api/workouts/sess-a1/sets/set-a2")
    assert r_wrong_sess.status_code == 404
    assert r_wrong_sess.json()["detail"] == "Set not found"
    r_unknown = await client.delete("/api/workouts/sess-a1/sets/no-such-set")
    assert r_unknown.status_code == 404
    assert r_unknown.json()["detail"] == "Set not found"

    assert _get_set_row(fake_db, "set-b1") is not None
    assert _get_set_row(fake_db, "set-a2") is not None
    assert _get_set_row(fake_db, "set-a1") is not None
