from datetime import date, datetime, timezone
from pathlib import Path
import re
import uuid

import pytest

from backend.schemas.common import ReviewType
from backend.services import dates as dates_service
from backend.services.ai.review import REVIEW_INSTRUCTIONS, find_unknown_numbers
from backend.services.ai.review_snapshot import build_review_snapshot


REPO_ROOT = Path(__file__).resolve().parents[2]


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def _seed_profile(fake_db, user_id: str = "user-a", tz: str = "UTC"):
    fake_db.table("profiles").upsert(
        {"id": user_id, "email": f"{user_id}@example.com", "timezone": tz},
        on_conflict="id",
    )


def _seed_exercise(
    fake_db,
    *,
    exercise_id: str,
    name: str,
    muscle_group: str = "chest",
    user_id: str = "user-a",
):
    fake_db.table("exercises").insert({
        "id": exercise_id,
        "user_id": user_id,
        "name": name,
        "name_key": name.lower(),
        "muscle_group": muscle_group,
        "is_archived": False,
    })


def _seed_session(
    fake_db,
    *,
    session_id: str,
    local_date: str = "2026-12-14",
    start_time: str = "2026-12-14T10:00:00+00:00",
    end_time: str | None = "2026-12-14T10:45:00+00:00",
    status: str = "completed",
    user_id: str = "user-a",
    routine_id: str | None = None,
):
    fake_db.table("workout_sessions").insert({
        "id": session_id,
        "user_id": user_id,
        "routine_id": routine_id,
        "client_id": f"cid-{session_id}",
        "start_time": start_time,
        "end_time": end_time,
        "status": status,
        "local_date": local_date,
    })


def _seed_raw_set(fake_db, row: dict):
    """Insert directly into fake_db.tables without triggering schema column check for legacy tests."""
    fake_db.tables.setdefault("workout_sets_logged", []).append(dict(row))


# ---------------------------------------------------------------------------
# 1. Migration 008 & README & fakes
# ---------------------------------------------------------------------------


def test_migration_008_defines_columns_defaults_and_guards():
    sql_path = REPO_ROOT / "backend" / "migrations" / "008_supersets_dropsets.sql"
    assert sql_path.exists(), "Missing migration 008_supersets_dropsets.sql"
    sql = sql_path.read_text(encoding="utf-8")

    assert "BEGIN;" in sql
    assert "COMMIT;" in sql
    assert "NOTIFY pgrst, 'reload schema';" in sql

    # Required columns and types/defaults
    assert re.search(
        r"routine_exercises.*?ADD\s+COLUMN\s+IF\s+NOT\s+EXISTS\s+superset_group\s+smallint",
        sql,
        re.IGNORECASE | re.DOTALL,
    )
    assert re.search(
        r"workout_sets_logged.*?ADD\s+COLUMN\s+IF\s+NOT\s+EXISTS\s+drop_index\s+integer\s+NOT\s+NULL\s+DEFAULT\s+0",
        sql,
        re.IGNORECASE | re.DOTALL,
    )
    assert re.search(
        r"workout_sets_logged.*?ADD\s+COLUMN\s+IF\s+NOT\s+EXISTS\s+superset_group\s+smallint",
        sql,
        re.IGNORECASE | re.DOTALL,
    )

    # Every ADD COLUMN must be guarded with IF NOT EXISTS
    for match in re.finditer(r"\bADD\s+COLUMN\b(?:\s+IF\s+NOT\s+EXISTS)?", sql, re.IGNORECASE):
        assert "IF NOT EXISTS" in match.group(0).upper(), f"Unguarded ADD COLUMN: {match.group(0)}"

    # Every ADD CONSTRAINT <name> must be preceded by DROP CONSTRAINT IF EXISTS <name>
    add_constraints = list(
        re.finditer(r"\bADD\s+CONSTRAINT\s+(\w+)", sql, re.IGNORECASE)
    )
    assert len(add_constraints) == 3
    for match in add_constraints:
        cname = match.group(1)
        preceding = sql[: match.start()]
        assert re.search(
            rf"DROP\s+CONSTRAINT\s+IF\s+EXISTS\s+{re.escape(cname)}\b",
            preceding,
            re.IGNORECASE,
        ), f"Constraint {cname} not guarded by DROP CONSTRAINT IF EXISTS"

    # Range checks present
    assert "1" in sql and "100" in sql
    assert "0" in sql and "20" in sql
    # No unique constraint on set_number, no index (check non-comment SQL)
    sql_no_comments = re.sub(r"--.*", "", sql)
    assert "UNIQUE" not in sql_no_comments.upper()
    assert "CREATE INDEX" not in sql_no_comments.upper()


def test_readme_mentions_migrations_001_to_008():
    readme = (REPO_ROOT / "README.md").read_text(encoding="utf-8")
    assert "`001` to `008`" in readme
    assert "`001` to `007`" not in readme


def test_fakes_include_new_columns():
    from backend.tests.fakes import CUTROUTE_TABLE_COLUMNS

    assert "superset_group" in CUTROUTE_TABLE_COLUMNS["routine_exercises"]
    assert "drop_index" in CUTROUTE_TABLE_COLUMNS["workout_sets_logged"]
    assert "superset_group" in CUTROUTE_TABLE_COLUMNS["workout_sets_logged"]


# ---------------------------------------------------------------------------
# 2. Shared helpers
# ---------------------------------------------------------------------------


def test_dropset_helpers_ownership_and_legacy_rows():
    from backend.services.dropsets import group_dropsets, is_main_set, main_sets_only

    assert is_main_set({}) is True
    assert is_main_set({"drop_index": None}) is True
    assert is_main_set({"drop_index": 0}) is True
    assert is_main_set({"drop_index": 1}) is False

    rows = [
        {"id": "m1", "session_id": "s1", "exercise_id": "e1", "set_number": 1, "logged_at": "2026-12-14T10:00:00Z"},
        {"id": "d1a", "session_id": "s1", "exercise_id": "e1", "set_number": 1, "drop_index": 1, "logged_at": "2026-12-14T10:01:00Z"},
        {"id": "m2", "session_id": "s1", "exercise_id": "e1", "set_number": 1, "drop_index": 0, "logged_at": "2026-12-14T10:05:00Z"},
        {"id": "d2a", "session_id": "s1", "exercise_id": "e1", "set_number": 1, "drop_index": 1, "logged_at": "2026-12-14T10:06:00Z"},
        {"id": "d2b", "session_id": "s1", "exercise_id": "e1", "set_number": 1, "drop_index": 2, "logged_at": "2026-12-14T10:07:00Z"},
    ]
    assert [r["id"] for r in main_sets_only(rows)] == ["m1", "m2"]
    grouped = group_dropsets(rows)
    assert [(m["id"], [d["id"] for d in ds]) for m, ds in grouped] == [
        ("m1", ["d1a"]),
        ("m2", ["d2a", "d2b"]),
    ]

    # No timestamps -> list order
    no_ts = [
        {"id": "m1", "session_id": "s1", "exercise_id": "e1", "set_number": 1},
        {"id": "d1", "session_id": "s1", "exercise_id": "e1", "set_number": 1, "drop_index": 1},
        {"id": "m2", "session_id": "s1", "exercise_id": "e1", "set_number": 1, "drop_index": 0},
        {"id": "d2", "session_id": "s1", "exercise_id": "e1", "set_number": 1, "drop_index": 1},
    ]
    assert [(m["id"], [d["id"] for d in ds]) for m, ds in group_dropsets(no_ts)] == [
        ("m1", ["d1"]),
        ("m2", ["d2"]),
    ]


# ---------------------------------------------------------------------------
# 3. Routines & superset validation
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_routine_superset_valid_groups_create_get_list_update(client, fake_db):
    for eid, name in [("e1", "Bench"), ("e2", "Row"), ("e3", "Fly"), ("e4", "Curl"), ("e5", "Pushdown"), ("e6", "Squat")]:
        _seed_exercise(fake_db, exercise_id=eid, name=name)

    # Valid: group 1 has 3 neighbours, group 2 has 2 neighbours, e6 is standalone
    res = await client.post("/api/routines", json={
        "name": "Upper",
        "exercises": [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 3, "superset_group": 1},
            {"exercise_id": "e2", "sort_order": 2, "target_sets": 3, "superset_group": 1},
            {"exercise_id": "e3", "sort_order": 3, "target_sets": 3, "superset_group": 1},
            {"exercise_id": "e6", "sort_order": 4, "target_sets": 3, "superset_group": None},
            {"exercise_id": "e4", "sort_order": 5, "target_sets": 3, "superset_group": 2},
            {"exercise_id": "e5", "sort_order": 6, "target_sets": 3, "superset_group": 2},
        ],
    })
    assert res.status_code == 201
    created = res.json()
    assert [e["superset_group"] for e in created["exercises"]] == [1, 1, 1, None, 2, 2]

    rid = created["id"]
    got = await client.get(f"/api/routines/{rid}")
    assert got.status_code == 200
    assert [e["superset_group"] for e in got.json()["exercises"]] == [1, 1, 1, None, 2, 2]

    listed = await client.get("/api/routines")
    assert listed.status_code == 200
    assert [e["superset_group"] for e in listed.json()[0]["exercises"]] == [1, 1, 1, None, 2, 2]


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "exercises",
    [
        # Single lone exercise in group
        [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 3, "superset_group": 1},
            {"exercise_id": "e2", "sort_order": 2, "target_sets": 3, "superset_group": None},
        ],
        # Split group (non-neighbours)
        [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 3, "superset_group": 1},
            {"exercise_id": "e2", "sort_order": 2, "target_sets": 3, "superset_group": None},
            {"exercise_id": "e3", "sort_order": 3, "target_sets": 3, "superset_group": 1},
        ],
        # Shared sort_order while a group is set
        [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 3, "superset_group": 1},
            {"exercise_id": "e2", "sort_order": 1, "target_sets": 3, "superset_group": 1},
        ],
        # Same group number reused in two separate runs of length >= 2
        [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 3, "superset_group": 1},
            {"exercise_id": "e2", "sort_order": 2, "target_sets": 3, "superset_group": 1},
            {"exercise_id": "e3", "sort_order": 3, "target_sets": 3, "superset_group": None},
            {"exercise_id": "e4", "sort_order": 4, "target_sets": 3, "superset_group": 1},
            {"exercise_id": "e5", "sort_order": 5, "target_sets": 3, "superset_group": 1},
        ],
    ],
)
async def test_routine_invalid_superset_refused_without_mutating_db(client, fake_db, exercises):
    for eid, name in [
        ("e1", "Bench"),
        ("e2", "Row"),
        ("e3", "Fly"),
        ("e4", "Curl"),
        ("e5", "Pushdown"),
    ]:
        _seed_exercise(fake_db, exercise_id=eid, name=name)

    # Create must fail with 422 and exact message, writing nothing
    bad_create = await client.post("/api/routines", json={"name": "Bad", "exercises": exercises})
    assert bad_create.status_code == 422
    assert bad_create.json()["detail"] == "A superset needs two or more exercises next to each other in the routine."
    assert fake_db.tables.get("routines", []) == []
    assert fake_db.tables.get("routine_exercises", []) == []

    # Valid routine to test update refusal keeps old exercises AND old name untouched
    ok = await client.post("/api/routines", json={
        "name": "Original",
        "exercises": [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 3},
            {"exercise_id": "e2", "sort_order": 2, "target_sets": 4},
        ],
    })
    assert ok.status_code == 201
    rid = ok.json()["id"]

    bad_update = await client.put(f"/api/routines/{rid}", json={"name": "Renamed", "exercises": exercises})
    assert bad_update.status_code == 422
    assert bad_update.json()["detail"] == "A superset needs two or more exercises next to each other in the routine."

    reloaded = await client.get(f"/api/routines/{rid}")
    assert reloaded.status_code == 200
    assert reloaded.json()["name"] == "Original"
    assert [(e["exercise_id"], e["target_sets"]) for e in reloaded.json()["exercises"]] == [("e1", 3), ("e2", 4)]


@pytest.mark.asyncio
async def test_routine_superset_group_bounds_and_duplicate_exercise(client, fake_db):
    _seed_exercise(fake_db, exercise_id="e1", name="Bench")
    _seed_exercise(fake_db, exercise_id="e2", name="Row")

    # Bounds: 0 and 101 rejected by schema
    for bad in (0, 101):
        res = await client.post("/api/routines", json={
            "name": "Bounds",
            "exercises": [
                {"exercise_id": "e1", "sort_order": 1, "target_sets": 3, "superset_group": bad},
                {"exercise_id": "e2", "sort_order": 2, "target_sets": 3, "superset_group": bad},
            ],
        })
        assert res.status_code == 422

    # Same exercise twice in routine still saves and loads (even with shared sort_order when no group is set)
    dup = await client.post("/api/routines", json={
        "name": "Dup",
        "exercises": [
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 3},
            {"exercise_id": "e1", "sort_order": 1, "target_sets": 2},
        ],
    })
    assert dup.status_code == 201
    got = await client.get(f"/api/routines/{dup.json()['id']}")
    assert len(got.json()["exercises"]) == 2


# ---------------------------------------------------------------------------
# 4. Logging sets (drops, idempotency, replay, ordering)
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_log_drop_requires_main_set_and_own_row_does_not_count(client, fake_db):
    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-1", name="Bench")
    sess_id = (await client.post("/api/workouts/start", json={"client_id": "s-drop-1"})).json()["id"]

    # Drop without any main set -> 409
    r_missing = await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-d1",
        "exercise_id": "ex-1",
        "set_number": 1,
        "drop_index": 1,
        "reps": 6,
        "weight_kg": 80.0,
    })
    assert r_missing.status_code == 409
    assert r_missing.json()["detail"] == "Log the main set before its drop."
    assert fake_db.tables.get("workout_sets_logged", []) == []

    # Log main set
    r_main = await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-m1",
        "exercise_id": "ex-1",
        "set_number": 1,
        "drop_index": 0,
        "superset_group": 1,
        "reps": 8,
        "weight_kg": 100.0,
    })
    assert r_main.status_code == 201
    assert r_main.json()["drop_index"] == 0
    assert r_main.json()["superset_group"] == 1

    # Retry SAME client_id turning the only main set into a drop -> 409 (own row doesn't count!)
    r_turn_orphan = await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-m1",
        "exercise_id": "ex-1",
        "set_number": 1,
        "drop_index": 1,
        "reps": 8,
        "weight_kg": 100.0,
    })
    assert r_turn_orphan.status_code == 409
    assert r_turn_orphan.json()["detail"] == "Log the main set before its drop."
    stored_main = fake_db.tables["workout_sets_logged"][0]
    assert stored_main["drop_index"] == 0

    # Valid drop with different client_id
    r_drop = await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-d1",
        "exercise_id": "ex-1",
        "set_number": 1,
        "drop_index": 1,
        "superset_group": 1,
        "reps": 6,
        "weight_kg": 80.0,
    })
    assert r_drop.status_code == 201
    assert r_drop.json()["drop_index"] == 1
    assert r_drop.json()["superset_group"] == 1

    # Retry drop returns 200 and keeps 1 row
    r_drop_retry = await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-d1",
        "exercise_id": "ex-1",
        "set_number": 1,
        "drop_index": 1,
        "superset_group": 1,
        "reps": 6,
        "weight_kg": 80.0,
    })
    assert r_drop_retry.status_code == 200
    assert r_drop_retry.json()["id"] == r_drop.json()["id"]
    assert len(fake_db.tables["workout_sets_logged"]) == 2

    # Same client_id with updated drop values updates row
    r_drop_update = await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-d1",
        "exercise_id": "ex-1",
        "set_number": 1,
        "drop_index": 1,
        "superset_group": 2,
        "reps": 7,
        "weight_kg": 75.0,
    })
    assert r_drop_update.status_code == 200
    assert r_drop_update.json()["reps"] == 7
    assert r_drop_update.json()["weight_kg"] == 75.0
    assert r_drop_update.json()["superset_group"] == 2
    assert len(fake_db.tables["workout_sets_logged"]) == 2

    # Replay drop after workout is finished -> 200, no duplicate
    fin = await client.put(f"/api/workouts/{sess_id}/finish")
    assert fin.status_code == 200
    assert fin.json()["sets_logged"] == 1  # main set only

    r_after_finish = await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-d1",
        "exercise_id": "ex-1",
        "set_number": 1,
        "drop_index": 1,
        "superset_group": 2,
        "reps": 7,
        "weight_kg": 75.0,
    })
    assert r_after_finish.status_code == 200
    assert len(fake_db.tables["workout_sets_logged"]) == 2

    # Mismatched drop_index or superset_group on finished replay -> 409
    r_bad_replay = await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-d1",
        "exercise_id": "ex-1",
        "set_number": 1,
        "drop_index": 1,
        "superset_group": 3,
        "reps": 7,
        "weight_kg": 75.0,
    })
    assert r_bad_replay.status_code == 409


@pytest.mark.asyncio
async def test_same_client_id_turned_from_main_into_drop_when_another_main_exists(client, fake_db):
    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-1", name="Bench")
    sess_id = (await client.post("/api/workouts/start", json={"client_id": "s-dup-main"})).json()["id"]

    await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-m1", "exercise_id": "ex-1", "set_number": 1, "drop_index": 0, "reps": 8, "weight_kg": 100.0,
    })
    await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-m2", "exercise_id": "ex-1", "set_number": 1, "drop_index": 0, "reps": 6, "weight_kg": 80.0,
    })

    # Turning cid-m2 into drop_index=1 succeeds because cid-m1 is another main set at set_number=1
    res = await client.post(f"/api/workouts/{sess_id}/sets", json={
        "client_id": "cid-m2", "exercise_id": "ex-1", "set_number": 1, "drop_index": 1, "reps": 6, "weight_kg": 80.0,
    })
    assert res.status_code == 200
    assert res.json()["drop_index"] == 1
    assert len(fake_db.tables["workout_sets_logged"]) == 2


@pytest.mark.asyncio
async def test_start_active_finish_order_by_set_number_then_drop_index(client, fake_db):
    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-1", name="Bench")
    sess_res = await client.post("/api/workouts/start", json={"client_id": "s-ord"})
    sess_id = sess_res.json()["id"]

    # Insert out of order
    for sid, sn, di in [("a", 2, 1), ("b", 1, 2), ("c", 1, 0), ("d", 2, 0), ("e", 1, 1)]:
        _seed_raw_set(fake_db, {
            "id": sid, "user_id": "user-a", "session_id": sess_id, "exercise_id": "ex-1",
            "exercise_name": "Bench", "set_number": sn, "drop_index": di, "reps": 8, "weight_kg": 60.0, "completed": True,
        })

    expected = [(1, 0), (1, 1), (1, 2), (2, 0), (2, 1)]
    active = await client.get("/api/workouts/active")
    assert [(s["set_number"], s["drop_index"]) for s in active.json()["sets"]] == expected

    replay = await client.post("/api/workouts/start", json={"client_id": "s-ord"})
    assert replay.status_code == 200
    assert [(s["set_number"], s["drop_index"]) for s in replay.json()["sets"]] == expected

    fin = await client.put(f"/api/workouts/{sess_id}/finish")
    assert fin.status_code == 200
    assert fin.json()["sets_logged"] == 2
    assert [(s["set_number"], s["drop_index"]) for s in fin.json()["session"]["sets"]] == expected

    fin2 = await client.put(f"/api/workouts/{sess_id}/finish")
    assert fin2.status_code == 200
    assert fin2.json()["sets_logged"] == 2


# ---------------------------------------------------------------------------
# 5. Deleting drops and main sets with drops
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_delete_middle_drop_renumbers_later_drops_only(client, fake_db):
    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-1", name="Bench")
    _seed_session(fake_db, session_id="sess-1", status="in_progress", end_time=None)
    for sid, sn, di, reps in [
        ("m1", 1, 0, 10),
        ("d1", 1, 1, 8),
        ("d2", 1, 2, 6),
        ("d3", 1, 3, 4),
        ("m2", 2, 0, 10),
        ("m2d1", 2, 1, 8),
    ]:
        _seed_raw_set(fake_db, {
            "id": sid, "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex-1",
            "exercise_name": "Bench", "set_number": sn, "drop_index": di, "reps": reps, "weight_kg": 80.0,
            "completed": True, "logged_at": f"2026-12-14T10:0{['m1','d1','d2','d3','m2','m2d1'].index(sid)}:00Z",
        })

    res = await client.delete("/api/workouts/sess-1/sets/d1")
    assert res.status_code == 200
    assert [(r["id"], r["set_number"], r["drop_index"]) for r in res.json()] == [
        ("m1", 1, 0),
        ("d2", 1, 1),
        ("d3", 1, 2),
        ("m2", 2, 0),
        ("m2d1", 2, 1),
    ]


@pytest.mark.asyncio
async def test_delete_drop_omits_vanished_later_drop_and_logs_warning(
    client, fake_db, monkeypatch, caplog
):
    import logging
    from backend.tests.fakes import FakeResponse

    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-1", name="Bench")
    _seed_session(fake_db, session_id="sess-1", status="in_progress", end_time=None)
    for idx, (sid, sn, di, reps) in enumerate([
        ("m1", 1, 0, 10),
        ("d1", 1, 1, 8),
        ("d2", 1, 2, 6),
        ("d3", 1, 3, 4),
    ]):
        _seed_raw_set(fake_db, {
            "id": sid, "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex-1",
            "exercise_name": "Bench", "set_number": sn, "drop_index": di, "reps": reps, "weight_kg": 80.0,
            "completed": True, "logged_at": f"2026-12-14T10:0{idx}:00Z",
        })

    orig_table = fake_db.table

    class VanishingDropUpdateQuery:
        def __init__(self, inner):
            self._inner = inner
            self._op = None
            self._eq_id = None

        def __getattr__(self, name):
            return getattr(self._inner, name)

        def update(self, values):
            self._op = "update"
            self._inner.update(values)
            return self

        def eq(self, col, val):
            if col == "id":
                self._eq_id = val
            self._inner.eq(col, val)
            return self

        async def execute(self):
            if self._op == "update" and self._eq_id == "d2":
                # Simulate d2 being deleted concurrently before renumbering update.
                fake_db.tables["workout_sets_logged"] = [
                    r for r in fake_db.tables["workout_sets_logged"] if r.get("id") != "d2"
                ]
                return FakeResponse([])
            return await self._inner.execute()

    monkeypatch.setattr(
        fake_db,
        "table",
        lambda n: VanishingDropUpdateQuery(orig_table(n)) if n == "workout_sets_logged" else orig_table(n),
    )

    with caplog.at_level(logging.WARNING, logger="cutroute.workouts"):
        res = await client.delete("/api/workouts/sess-1/sets/d1")

    assert res.status_code == 200
    assert [(r["id"], r["set_number"], r["drop_index"]) for r in res.json()] == [
        ("m1", 1, 0),
        ("d3", 1, 2),
    ]
    assert any(
        "Set vanished while renumbering in session sess-1 for user user-a" in rec.message
        for rec in caplog.records
    )


@pytest.mark.asyncio
async def test_delete_main_set_with_drops_atomic_and_renumbers_later_groups(client, fake_db, monkeypatch):
    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-1", name="Bench")
    _seed_session(fake_db, session_id="sess-1", status="in_progress", end_time=None)
    for idx, (sid, sn, di) in enumerate([
        ("m1", 1, 0),
        ("m1d1", 1, 1),
        ("m2", 2, 0),
        ("m2d1", 2, 1),
        ("m2d2", 2, 2),
        ("m3", 3, 0),
        ("m3d1", 3, 1),
    ]):
        _seed_raw_set(fake_db, {
            "id": sid, "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex-1",
            "exercise_name": "Bench", "set_number": sn, "drop_index": di, "reps": 8, "weight_kg": 80.0,
            "completed": True, "logged_at": f"2026-12-14T10:0{idx}:00Z",
        })

    delete_calls = []
    update_calls = []
    orig_table = fake_db.table

    class SpyQuery:
        def __init__(self, inner):
            self._inner = inner
            self._op = None
            self._in_ids = None
            self._upd = None

        def __getattr__(self, name):
            return getattr(self._inner, name)

        def delete(self):
            self._op = "delete"
            self._inner.delete()
            return self

        def update(self, values):
            self._op = "update"
            self._upd = dict(values)
            self._inner.update(values)
            return self

        def eq(self, col, val):
            self._inner.eq(col, val)
            return self

        def select(self, cols="*"):
            self._op = "select"
            self._inner.select(cols)
            return self

        def in_(self, col, vals):
            if col == "id":
                self._in_ids = list(vals)
            self._inner.in_(col, vals)
            return self

        async def execute(self):
            if self._op == "delete":
                delete_calls.append(self._in_ids)
            elif self._op == "update":
                update_calls.append((self._in_ids, self._upd))
            return await self._inner.execute()

    monkeypatch.setattr(fake_db, "table", lambda n: SpyQuery(orig_table(n)) if n == "workout_sets_logged" else orig_table(n))

    res = await client.delete("/api/workouts/sess-1/sets/m2")
    assert res.status_code == 200
    assert [(r["id"], r["set_number"], r["drop_index"]) for r in res.json()] == [
        ("m1", 1, 0),
        ("m1d1", 1, 1),
        ("m3", 2, 0),
        ("m3d1", 2, 1),
    ]
    # Single delete request for m2 + its 2 drops
    assert len(delete_calls) == 1
    assert set(delete_calls[0]) == {"m2", "m2d1", "m2d2"}
    # Single update request for m3 + its drop; m1 + m1d1 untouched
    assert len(update_calls) == 1
    assert set(update_calls[0][0]) == {"m3", "m3d1"}
    assert update_calls[0][1] == {"set_number": 2}


@pytest.mark.asyncio
async def test_delete_duplicate_exercise_main_set_removes_only_its_drops(client, fake_db):
    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-1", name="Bench")
    _seed_session(fake_db, session_id="sess-1", status="in_progress", end_time=None)
    # Two main sets sharing set_number=1 with their own drops
    for sid, sn, di, ts in [
        ("mA", 1, 0, "2026-12-14T10:00:00Z"),
        ("dA", 1, 1, "2026-12-14T10:01:00Z"),
        ("mB", 1, 0, "2026-12-14T10:05:00Z"),
        ("dB", 1, 1, "2026-12-14T10:06:00Z"),
    ]:
        _seed_raw_set(fake_db, {
            "id": sid, "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex-1",
            "exercise_name": "Bench", "set_number": sn, "drop_index": di, "reps": 8, "weight_kg": 80.0,
            "completed": True, "logged_at": ts,
        })

    res = await client.delete("/api/workouts/sess-1/sets/mA")
    assert res.status_code == 200
    assert [(r["id"], r["set_number"], r["drop_index"]) for r in res.json()] == [
        ("mB", 1, 0),
        ("dB", 1, 1),
    ]


# ---------------------------------------------------------------------------
# 6. Every reader of logged sets ("What counts" table) + legacy rows
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_what_counts_table_stats_lifts_previous_history_detail_and_records(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 14, 12, 0, tzinfo=timezone.utc))
    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-bench", name="Bench Press", muscle_group="chest")
    _seed_exercise(fake_db, exercise_id="ex-bw", name="Push-up", muscle_group="chest")

    # Earlier session (old row WITHOUT drop_index column -> treated as main set)
    _seed_session(
        fake_db,
        session_id="sess-1",
        local_date="2026-12-07",
        start_time="2026-12-07T10:00:00+00:00",
        end_time="2026-12-07T10:30:00+00:00",
    )
    _seed_raw_set(fake_db, {
        "id": "old-1", "user_id": "user-a", "session_id": "sess-1", "exercise_id": "ex-bench",
        "exercise_name": "Bench Press", "set_number": 1, "reps": 5, "weight_kg": 100.0,
        "completed": True, "logged_at": "2026-12-07T10:05:00+00:00",
    })  # est_1rm = 100 * (1 + 5/30) = 116.67

    # Current session: main set has lower est_1rm (80 * (1 + 10/30) = 106.67),
    # BUT drop has HUGE est_1rm (150 * (1 + 10/30) = 200.0) -> MUST NOT create a record!
    _seed_session(
        fake_db,
        session_id="sess-2",
        local_date="2026-12-14",
        start_time="2026-12-14T10:00:00+00:00",
        end_time="2026-12-14T10:40:00+00:00",
    )
    _seed_raw_set(fake_db, {
        "id": "c-m1", "user_id": "user-a", "session_id": "sess-2", "exercise_id": "ex-bench",
        "exercise_name": "Bench Press", "set_number": 1, "drop_index": 0, "superset_group": 1,
        "reps": 10, "weight_kg": 80.0, "completed": True, "logged_at": "2026-12-14T10:05:00+00:00",
    })
    _seed_raw_set(fake_db, {
        "id": "c-d1", "user_id": "user-a", "session_id": "sess-2", "exercise_id": "ex-bench",
        "exercise_name": "Bench Press", "set_number": 1, "drop_index": 1, "superset_group": 1,
        "reps": 10, "weight_kg": 150.0, "completed": True, "logged_at": "2026-12-14T10:06:00+00:00",
    })
    # Bodyweight exercise with 0 kg main and 10 kg drop -> NOT bodyweight (all rows check)
    _seed_raw_set(fake_db, {
        "id": "bw-m1", "user_id": "user-a", "session_id": "sess-2", "exercise_id": "ex-bw",
        "exercise_name": "Push-up", "set_number": 1, "drop_index": 0,
        "reps": 12, "weight_kg": 0.0, "completed": True, "logged_at": "2026-12-14T10:10:00+00:00",
    })
    _seed_raw_set(fake_db, {
        "id": "bw-d1", "user_id": "user-a", "session_id": "sess-2", "exercise_id": "ex-bw",
        "exercise_name": "Push-up", "set_number": 1, "drop_index": 1,
        "reps": 8, "weight_kg": 10.0, "completed": True, "logged_at": "2026-12-14T10:11:00+00:00",
    })

    # Detail: returns drop_index (0 for legacy) and superset_group; no PR for bench
    detail = await client.get("/api/workouts/sess-2")
    assert detail.status_code == 200
    d = detail.json()
    assert d["record_exercise_ids"] == []
    bench_sets = [s for s in d["sets"] if s["exercise_id"] == "ex-bench"]
    assert [(s["set_number"], s["drop_index"], s["superset_group"]) for s in bench_sets] == [(1, 0, 1), (1, 1, 1)]

    old_detail = await client.get("/api/workouts/sess-1")
    assert old_detail.status_code == 200
    assert old_detail.json()["sets"][0]["drop_index"] == 0

    # Previous: returns all rows sorted by (set_number, drop_index)
    prev = await client.get("/api/exercises/ex-bench/previous")
    assert prev.status_code == 200
    assert prev.json()["sets"] == [
        {"set_number": 1, "drop_index": 0, "reps": 10, "weight_kg": 80.0},
        {"set_number": 1, "drop_index": 1, "reps": 10, "weight_kg": 150.0},
    ]

    # History: volume from all rows, top_weight/top_reps/est_1rm/is_pr from main sets only
    hist = await client.get("/api/exercises/ex-bench/history")
    assert hist.status_code == 200
    p1, p2 = hist.json()
    assert p1["sets"][0]["drop_index"] == 0
    assert p2["volume_kg"] == 10 * 80.0 + 10 * 150.0  # 2300
    assert p2["top_weight_kg"] == 80.0
    assert p2["top_reps"] == 10
    assert p2["est_1rm_kg"] == round(80.0 * (1 + 10 / 30), 2)
    assert p2["is_pr"] is False
    assert [(s["set_number"], s["drop_index"]) for s in p2["sets"]] == [(1, 0), (1, 1)]

    # Lifts: top_weight/top_reps from main sets; bodyweight checks all rows
    lifts = await client.get("/api/exercises/lifts")
    assert lifts.status_code == 200
    by_id = {l["exercise_id"]: l for l in lifts.json()}
    assert by_id["ex-bench"]["points"][-1]["top_weight_kg"] == 80.0
    assert by_id["ex-bench"]["points"][-1]["top_reps"] == 10
    assert by_id["ex-bw"]["bodyweight"] is False
    assert by_id["ex-bw"]["points"][-1]["top_reps"] == 12

    # Stats: volume from all rows, sets/muscle sets from main sets
    stats = await client.get("/api/workouts/stats?weeks=2")
    assert stats.status_code == 200
    l7 = stats.json()["last_7_days"]
    assert l7["sets"] == 2  # only bench main + push-up main
    assert l7["volume_kg"] == 10 * 80.0 + 10 * 150.0 + 12 * 0.0 + 8 * 10.0  # 2380
    assert stats.json()["muscles"][0] == {"muscle_group": "chest", "sets_7d": 2, "avg_sets_4w": None}


@pytest.mark.asyncio
async def test_compute_record_exercise_ids_ignores_earlier_session_drop(client, fake_db):
    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-1", name="Bench")
    _seed_session(fake_db, session_id="s1", local_date="2026-12-07", start_time="2026-12-07T10:00:00Z")
    _seed_raw_set(fake_db, {
        "id": "s1-m", "user_id": "user-a", "session_id": "s1", "exercise_id": "ex-1",
        "exercise_name": "Bench", "set_number": 1, "drop_index": 0, "reps": 5, "weight_kg": 80.0, "completed": True,
    })
    _seed_raw_set(fake_db, {
        "id": "s1-d", "user_id": "user-a", "session_id": "s1", "exercise_id": "ex-1",
        "exercise_name": "Bench", "set_number": 1, "drop_index": 1, "reps": 10, "weight_kg": 150.0, "completed": True,
    })
    _seed_session(fake_db, session_id="s2", local_date="2026-12-14", start_time="2026-12-14T10:00:00Z")
    _seed_raw_set(fake_db, {
        "id": "s2-m", "user_id": "user-a", "session_id": "s2", "exercise_id": "ex-1",
        "exercise_name": "Bench", "set_number": 1, "drop_index": 0, "reps": 5, "weight_kg": 90.0, "completed": True,
    })

    detail = await client.get("/api/workouts/s2")
    assert detail.status_code == 200
    assert detail.json()["record_exercise_ids"] == ["ex-1"]


# ---------------------------------------------------------------------------
# 7. AI review snapshot & instructions & number check
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_ai_review_snapshot_old_data_unchanged(fake_db):
    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-1", name="Bench Press")
    _seed_session(fake_db, session_id="s1", local_date="2026-12-10", start_time="2026-12-10T10:00:00Z", end_time="2026-12-10T10:40:00Z")
    _seed_raw_set(fake_db, {
        "id": "p1", "user_id": "user-a", "session_id": "s1", "exercise_id": "ex-1",
        "exercise_name": "Bench Press", "set_number": 1, "reps": 8, "weight_kg": 80.0,
        "completed": True, "logged_at": "2026-12-10T10:05:00Z",
    })
    _seed_session(fake_db, session_id="s2", local_date="2026-12-14", start_time="2026-12-14T10:00:00Z", end_time="2026-12-14T10:45:00Z")
    _seed_raw_set(fake_db, {
        "id": "t1", "user_id": "user-a", "session_id": "s2", "exercise_id": "ex-1",
        "exercise_name": "Bench Press", "set_number": 1, "reps": 8, "weight_kg": 82.5,
        "completed": True, "logged_at": "2026-12-14T10:05:00Z",
    })

    snap = await build_review_snapshot(
        fake_db,
        user_id="user-a",
        review_type=ReviewType.DAILY_WORKOUT,
        target_date=date(2026, 12, 14),
        local_today=date(2026, 12, 14),
    )
    assert snap == {
        "date": "2026-12-14",
        "weekday": "Monday",
        "sessions": [
            {
                "routine_name": None,
                "minutes": 45,
                "effort_rating": None,
                "effort_words": None,
                "exercises": [
                    {
                        "name": "Bench Press",
                        "sets": [{"reps": 8, "weight_kg": 82.5}],
                        "sets_count": 1,
                        "heaviest_weight_kg": 82.5,
                        "total_lifted_kg": 660,
                        "last_time": {
                            "days_before": 4,
                            "sets": [{"reps": 8, "weight_kg": 80}],
                            "heaviest_weight_kg": 80,
                            "total_lifted_kg": 640,
                            "heaviest_weight_diff_kg": 2.5,
                            "total_lifted_diff_kg": 20,
                        },
                    }
                ],
                "totals": {"exercises": 1, "sets": 1, "total_lifted_kg": 660},
            }
        ],
        "totals": {"sessions": 1, "minutes": 45, "exercises": 1, "sets": 1, "total_lifted_kg": 660},
        "cardio": [],
    }


@pytest.mark.asyncio
async def test_ai_review_snapshot_drops_and_superset_with_and_weekly(fake_db):
    _seed_profile(fake_db)
    _seed_exercise(fake_db, exercise_id="ex-1", name="Bench Press", muscle_group="chest")
    _seed_exercise(fake_db, exercise_id="ex-2", name="Cable Row", muscle_group="back")
    _seed_exercise(fake_db, exercise_id="ex-3", name="Squat", muscle_group="quads")

    # Earlier session with a drop
    _seed_session(fake_db, session_id="s-prev", local_date="2026-12-10", start_time="2026-12-10T10:00:00Z", end_time="2026-12-10T10:40:00Z")
    _seed_raw_set(fake_db, {
        "id": "p1", "user_id": "user-a", "session_id": "s-prev", "exercise_id": "ex-1",
        "exercise_name": "Bench Press", "set_number": 1, "drop_index": 0, "reps": 8, "weight_kg": 80.0,
        "completed": True, "logged_at": "2026-12-10T10:05:00Z",
    })
    _seed_raw_set(fake_db, {
        "id": "p1d", "user_id": "user-a", "session_id": "s-prev", "exercise_id": "ex-1",
        "exercise_name": "Bench Press", "set_number": 1, "drop_index": 1, "reps": 5, "weight_kg": 60.0,
        "completed": True, "logged_at": "2026-12-10T10:06:00Z",
    })
    # Cable Row in s-prev with same group 1 MUST NOT leak into s-today's superset_with
    _seed_raw_set(fake_db, {
        "id": "p2", "user_id": "user-a", "session_id": "s-prev", "exercise_id": "ex-3",
        "exercise_name": "Squat", "set_number": 1, "drop_index": 0, "superset_group": 1, "reps": 5, "weight_kg": 100.0,
        "completed": True, "logged_at": "2026-12-10T10:10:00Z",
    })

    # Today: Bench Press + Cable Row share superset_group=1; Bench Press set 1 has drop (6 x 73.5)
    _seed_session(fake_db, session_id="s-today", local_date="2026-12-14", start_time="2026-12-14T10:00:00Z", end_time="2026-12-14T10:45:00Z")
    _seed_raw_set(fake_db, {
        "id": "t1", "user_id": "user-a", "session_id": "s-today", "exercise_id": "ex-1",
        "exercise_name": "Bench Press", "set_number": 1, "drop_index": 0, "superset_group": 1,
        "reps": 8, "weight_kg": 100.0, "completed": True, "logged_at": "2026-12-14T10:05:00Z",
    })
    _seed_raw_set(fake_db, {
        "id": "t1d", "user_id": "user-a", "session_id": "s-today", "exercise_id": "ex-1",
        "exercise_name": "Bench Press", "set_number": 1, "drop_index": 1, "superset_group": 1,
        "reps": 6, "weight_kg": 73.5, "completed": True, "logged_at": "2026-12-14T10:06:00Z",
    })
    _seed_raw_set(fake_db, {
        "id": "t2", "user_id": "user-a", "session_id": "s-today", "exercise_id": "ex-2",
        "exercise_name": "Cable Row", "set_number": 1, "drop_index": 0, "superset_group": 1,
        "reps": 10, "weight_kg": 60.0, "completed": True, "logged_at": "2026-12-14T10:07:00Z",
    })

    snap = await build_review_snapshot(
        fake_db,
        user_id="user-a",
        review_type=ReviewType.DAILY_WORKOUT,
        target_date=date(2026, 12, 14),
        local_today=date(2026, 12, 14),
    )
    exs = snap["sessions"][0]["exercises"]
    bench, row = exs[0], exs[1]

    assert bench["sets"] == [{"reps": 8, "weight_kg": 100, "drops": [{"reps": 6, "weight_kg": 73.5}]}]
    assert bench["sets_count"] == 1
    assert bench["heaviest_weight_kg"] == 100
    assert bench["total_lifted_kg"] == 1241  # 8*100 + 6*73.5
    assert bench["superset_with"] == ["Cable Row"]
    assert bench["last_time"]["sets"] == [{"reps": 8, "weight_kg": 80, "drops": [{"reps": 5, "weight_kg": 60}]}]
    assert bench["last_time"]["total_lifted_kg"] == 940  # 8*80 + 5*60
    assert bench["last_time"]["total_lifted_diff_kg"] == 301

    assert row["superset_with"] == ["Bench Press"]
    assert "drops" not in row["sets"][0]
    assert snap["sessions"][0]["totals"] == {"exercises": 2, "sets": 2, "total_lifted_kg": 1841}

    # Number check accepts numbers that only appear inside drops
    assert find_unknown_numbers("You dropped to 73.5 kg for 6 reps.", snap) == []

    # Weekly snapshot: sets counts main sets, total_lifted_kg counts everything
    weekly = await build_review_snapshot(
        fake_db,
        user_id="user-a",
        review_type=ReviewType.WEEKLY,
        target_date=date(2026, 12, 14),
        local_today=date(2026, 12, 14),
    )
    assert weekly["totals"]["sets"] == 4  # p1, p2, t1, t2 (excludes p1d and t1d)
    assert weekly["totals"]["total_lifted_kg"] == 940 + 500 + 1241 + 600


def test_review_instructions_mention_drops_and_superset_with():
    assert "drops" in REVIEW_INSTRUCTIONS
    assert "superset_with" in REVIEW_INSTRUCTIONS


# ---------------------------------------------------------------------------
# 8. Two-user isolation with new fields
# ---------------------------------------------------------------------------


@pytest.mark.asyncio
async def test_two_users_cannot_reach_each_others_rows_with_new_fields(client, fake_db, as_user):
    _seed_profile(fake_db, "user-a")
    _seed_profile(fake_db, "user-b")
    _seed_exercise(fake_db, exercise_id="ex-a", name="Bench", user_id="user-a")
    _seed_exercise(fake_db, exercise_id="ex-b", name="Row", user_id="user-b")

    as_user("user-a")
    sess_a = (await client.post("/api/workouts/start", json={"client_id": "sa"})).json()["id"]
    m_a = (await client.post(f"/api/workouts/{sess_a}/sets", json={
        "client_id": "ma", "exercise_id": "ex-a", "set_number": 1, "drop_index": 0, "superset_group": 1, "reps": 8, "weight_kg": 100.0,
    })).json()
    d_a = (await client.post(f"/api/workouts/{sess_a}/sets", json={
        "client_id": "da", "exercise_id": "ex-a", "set_number": 1, "drop_index": 1, "superset_group": 1, "reps": 6, "weight_kg": 80.0,
    })).json()

    as_user("user-b")
    sess_b = (await client.post("/api/workouts/start", json={"client_id": "sb"})).json()["id"]
    # User B cannot log a drop against User A's main set
    r_drop_b = await client.post(f"/api/workouts/{sess_b}/sets", json={
        "client_id": "db", "exercise_id": "ex-b", "set_number": 1, "drop_index": 1, "reps": 6, "weight_kg": 80.0,
    })
    assert r_drop_b.status_code == 409
    # User B cannot delete User A's drop
    assert (await client.delete(f"/api/workouts/{sess_a}/sets/{d_a['id']}")).status_code == 404
    assert (await client.delete(f"/api/workouts/{sess_b}/sets/{d_a['id']}")).status_code == 404
    # User B cannot edit User A's drop
    assert (await client.patch(f"/api/workouts/{sess_a}/sets/{d_a['id']}", json={"reps": 1})).status_code == 404
    # User A's rows are untouched
    as_user("user-a")
    detail_a = (await client.get(f"/api/workouts/{sess_a}")).json()
    assert [s["id"] for s in detail_a["sets"]] == [m_a["id"], d_a["id"]]
    assert detail_a["sets"][1]["reps"] == 6
