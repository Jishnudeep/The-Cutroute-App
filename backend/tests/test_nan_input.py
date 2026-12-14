import pytest


BAD_NUMBERS = ["NaN", "Infinity", "-Infinity", "1e400", '"NaN"']


def _assert_clean_422(res):
    assert res.status_code == 422, f"Expected 422, got {res.status_code}: {res.text}"
    body = res.json()
    assert isinstance(body["detail"], list)
    assert len(body["detail"]) >= 1
    for item in body["detail"]:
        assert set(item.keys()) == {"type", "loc", "msg"}
        assert isinstance(item["msg"], str) and item["msg"]


@pytest.mark.asyncio
@pytest.mark.parametrize("bad", BAD_NUMBERS)
@pytest.mark.parametrize("field", ["weight_kg", "height_cm", "target_weight_kg", "weekly_rate_kg"])
async def test_profile_update_rejects_non_finite_raw_json_with_422(client, fake_db, bad, field):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "weight_kg": 80.0,
        "height_cm": 180.0,
        "target_weight_kg": 75.0,
        "weekly_rate_kg": 0.5,
    })

    raw = f'{{"{field}": {bad}}}'.encode("utf-8")
    res = await client.put("/api/profiles/me", content=raw, headers={"Content-Type": "application/json"})
    _assert_clean_422(res)
    assert fake_db.tables["profiles"][0][field] in (80.0, 180.0, 75.0, 0.5)


@pytest.mark.asyncio
@pytest.mark.parametrize("bad", BAD_NUMBERS)
async def test_log_weight_rejects_non_finite_raw_json_with_422(client, fake_db, bad):
    raw = f'{{"weight_kg": {bad}, "date": "2026-03-01"}}'.encode("utf-8")
    res = await client.post("/api/weight", content=raw, headers={"Content-Type": "application/json"})
    _assert_clean_422(res)
    assert fake_db.tables.get("body_weight_log", []) == []


@pytest.mark.asyncio
@pytest.mark.parametrize("bad", BAD_NUMBERS)
async def test_log_set_rejects_non_finite_raw_json_with_422(client, fake_db, bad):
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    fake_db.table("exercises").insert({
        "id": "ex-1", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads",
    })
    sess_id = (await client.post("/api/workouts/start", json={"client_id": "sess-nan"})).json()["id"]

    raw = (
        f'{{"client_id": "set-nan", "exercise_id": "ex-1", "set_number": 1, "reps": 8, "weight_kg": {bad}}}'
    ).encode("utf-8")
    res = await client.post(
        f"/api/workouts/{sess_id}/sets",
        content=raw,
        headers={"Content-Type": "application/json"},
    )
    _assert_clean_422(res)
    assert fake_db.tables.get("workout_sets_logged", []) == []


@pytest.mark.asyncio
@pytest.mark.parametrize("bad", BAD_NUMBERS)
async def test_routine_start_weight_rejects_non_finite_raw_json_with_422(client, fake_db, bad):
    fake_db.table("exercises").insert({
        "id": "ex-1", "user_id": "user-a", "name": "Squat", "name_key": "squat", "muscle_group": "quads",
    })

    raw = (
        f'{{"name": "Leg Day", "exercises": [{{"exercise_id": "ex-1", "sort_order": 1, "target_sets": 3, "start_weight_kg": {bad}}}]}}'
    ).encode("utf-8")
    res = await client.post("/api/routines", content=raw, headers={"Content-Type": "application/json"})
    _assert_clean_422(res)
    assert fake_db.tables.get("routines", []) == []
    assert fake_db.tables.get("routine_exercises", []) == []


@pytest.mark.asyncio
async def test_weight_and_height_edges_accepted(client, fake_db):
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "onboarding_completed": False,
    })

    for w in (35, 300):
        r_prof = await client.put("/api/profiles/me", json={"weight_kg": w})
        assert r_prof.status_code == 200
        assert r_prof.json()["weight_kg"] == float(w)

        r_wt = await client.post("/api/weight", json={"weight_kg": w, "date": "2026-03-01"})
        assert r_wt.status_code == 200
        assert r_wt.json()["weight_kg"] == float(w)

    for h in (120, 230):
        r_h = await client.put("/api/profiles/me", json={"height_cm": h})
        assert r_h.status_code == 200
        assert r_h.json()["height_cm"] == float(h)

    # Below / above edges rejected with 422
    assert (await client.post("/api/weight", json={"weight_kg": 34.9, "date": "2026-03-01"})).status_code == 422
    assert (await client.post("/api/weight", json={"weight_kg": 300.1, "date": "2026-03-01"})).status_code == 422
