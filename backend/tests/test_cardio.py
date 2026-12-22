from datetime import datetime, timezone
import uuid
import pytest
from httpx import ASGITransport, AsyncClient

from backend.main import app
from backend.services import dates as dates_service
from backend.tests.fakes import FakeQuery, FakeUniqueViolation


def _valid_session(**overrides) -> dict:
    base = {
        "activity_type": "running",
        "intensity": "moderate",
        "duration_minutes": 30,
        "date": "2026-12-14",
    }
    base.update(overrides)
    return base


# --- 401 without overrides and without Authorization header ---

@pytest.mark.asyncio
@pytest.mark.parametrize(
    "method,path,body",
    [
        ("POST", "/api/cardio/sessions", _valid_session()),
        ("GET", "/api/cardio/sessions", None),
        ("DELETE", f"/api/cardio/sessions/{uuid.uuid4()}", None),
        ("POST", "/api/cardio/steps", {"step_count": 5000, "date": "2026-12-14"}),
        ("GET", "/api/cardio/steps", None),
    ],
)
async def test_cardio_endpoints_require_auth_401(method, path, body):
    saved = dict(app.dependency_overrides)
    app.dependency_overrides.clear()
    try:
        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as anon_client:
            res = await anon_client.request(method, path, json=body)
        assert res.status_code == 401
        assert res.json()["detail"] == "Not signed in."
    finally:
        app.dependency_overrides.update(saved)


# --- Bounds and closed lists ---

@pytest.mark.asyncio
@pytest.mark.parametrize(
    "field,val",
    [
        ("activity_type", "walking"),
        ("activity_type", "running"),
        ("activity_type", "cycling"),
        ("activity_type", "swimming"),
        ("activity_type", "other"),
        ("intensity", "low"),
        ("intensity", "moderate"),
        ("intensity", "high"),
        ("duration_minutes", 1),
        ("duration_minutes", 600),
        ("calories_burned", None),
        ("calories_burned", 0),
        ("calories_burned", 5000),
        ("distance_km", None),
        ("distance_km", 0.0),
        ("distance_km", 500.0),
    ],
)
async def test_create_cardio_session_valid_bounds_and_lists_accepted(client, fake_db, field, val):
    res = await client.post("/api/cardio/sessions", json=_valid_session(**{field: val}))
    assert res.status_code == 201
    data = res.json()
    assert "type" not in data
    # Stored row writes type = activity_type for NOT NULL column
    stored = [r for r in fake_db.tables["cardio_sessions"] if r["id"] == data["id"]][0]
    assert stored["type"] == data["activity_type"]


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "field,val",
    [
        ("activity_type", "rowing"),
        ("activity_type", None),
        ("intensity", "extreme"),
        ("intensity", None),
        ("duration_minutes", 0),
        ("duration_minutes", 601),
        ("duration_minutes", 30.5),
        ("calories_burned", -1),
        ("calories_burned", 5001),
        ("distance_km", -0.1),
        ("distance_km", 500.1),
        ("distance_km", "NaN"),
        ("distance_km", "Infinity"),
        ("distance_km", "-Infinity"),
        ("date", "not-a-date"),
        ("id", "not-a-uuid"),
    ],
)
async def test_create_cardio_session_invalid_bounds_and_lists_rejected_422(client, field, val):
    res = await client.post("/api/cardio/sessions", json=_valid_session(**{field: val}))
    assert res.status_code == 422


@pytest.mark.asyncio
async def test_create_cardio_session_rejects_legacy_type_field(client):
    res = await client.post("/api/cardio/sessions", json=_valid_session(type="running"))
    assert res.status_code == 422


@pytest.mark.asyncio
@pytest.mark.parametrize("step_count", [0, 100000])
async def test_log_steps_valid_bounds_accepted(client, step_count):
    res = await client.post("/api/cardio/steps", json={"step_count": step_count, "date": "2026-12-14"})
    assert res.status_code == 200
    assert res.json()["step_count"] == step_count


@pytest.mark.asyncio
@pytest.mark.parametrize("step_count", [-1, 100001])
async def test_log_steps_invalid_bounds_rejected_422(client, step_count):
    res = await client.post("/api/cardio/steps", json={"step_count": step_count, "date": "2026-12-14"})
    assert res.status_code == 422


@pytest.mark.asyncio
@pytest.mark.parametrize("days", [0, 401])
async def test_cardio_get_days_out_of_bounds_rejected_422(client, days):
    assert (await client.get(f"/api/cardio/sessions?days={days}")).status_code == 422
    assert (await client.get(f"/api/cardio/steps?days={days}")).status_code == 422


# --- Idempotent create, 23505 race, 409 cross-user ---

@pytest.mark.asyncio
async def test_create_cardio_session_idempotent_on_id(client, fake_db):
    sess_id = str(uuid.uuid4())
    res1 = await client.post(
        "/api/cardio/sessions",
        json=_valid_session(id=sess_id, activity_type="cycling", duration_minutes=45),
    )
    assert res1.status_code == 201
    stored = res1.json()
    assert stored["id"] == sess_id

    res2 = await client.post(
        "/api/cardio/sessions",
        json=_valid_session(id=sess_id, activity_type="walking", duration_minutes=15),
    )
    assert res2.status_code == 200
    assert res2.json() == stored

    rows = [r for r in fake_db.tables["cardio_sessions"] if r["id"] == sess_id]
    assert len(rows) == 1
    assert rows[0]["duration_minutes"] == 45


@pytest.mark.asyncio
async def test_create_cardio_session_23505_race_returns_200(client, fake_db, monkeypatch):
    sess_id = str(uuid.uuid4())
    concurrent_row = {
        "id": sess_id,
        "user_id": "user-a",
        "type": "swimming",
        "activity_type": "swimming",
        "intensity": "high",
        "duration_minutes": 40,
        "calories_burned": 380,
        "distance_km": 1.5,
        "date": "2026-12-14",
        "created_at": "2026-12-14T12:00:00+00:00",
        "updated_at": "2026-12-14T12:00:00+00:00",
    }

    orig_table = fake_db.table

    class RaceTableProxy:
        def __init__(self, inner: FakeQuery):
            self._inner = inner

        def __getattr__(self, name):
            return getattr(self._inner, name)

        def insert(self, row_or_list):
            fake_db.tables.setdefault("cardio_sessions", []).append(dict(concurrent_row))
            raise FakeUniqueViolation("duplicate key value violates unique constraint")

    def racing_table(name: str):
        q = orig_table(name)
        if name == "cardio_sessions":
            return RaceTableProxy(q)
        return q

    monkeypatch.setattr(fake_db, "table", racing_table)

    res = await client.post("/api/cardio/sessions", json=_valid_session(id=sess_id))
    assert res.status_code == 200
    assert res.json()["activity_type"] == "swimming"
    assert "type" not in res.json()


@pytest.mark.asyncio
async def test_create_cardio_session_with_other_users_id_returns_409(client, as_user, fake_db):
    sess_id = str(uuid.uuid4())
    as_user("user-a")
    assert (await client.post("/api/cardio/sessions", json=_valid_session(id=sess_id))).status_code == 201

    as_user("user-b")
    assert (await client.post("/api/cardio/sessions", json=_valid_session(id=sess_id))).status_code == 409

    rows = [r for r in fake_db.tables["cardio_sessions"] if r["id"] == sess_id]
    assert len(rows) == 1
    assert rows[0]["user_id"] == "user-a"


# --- Delete, legacy null rows, steps upsert ---

@pytest.mark.asyncio
async def test_delete_cardio_session_404_and_invalid_uuid_422(client, as_user, fake_db):
    sess_id = str(uuid.uuid4())
    as_user("user-a")
    await client.post("/api/cardio/sessions", json=_valid_session(id=sess_id))

    assert (await client.delete("/api/cardio/sessions/not-a-uuid")).status_code == 422
    assert (await client.delete(f"/api/cardio/sessions/{uuid.uuid4()}")).status_code == 404

    as_user("user-b")
    assert (await client.delete(f"/api/cardio/sessions/{sess_id}")).status_code == 404
    assert len(fake_db.tables["cardio_sessions"]) == 1

    as_user("user-a")
    res = await client.delete(f"/api/cardio/sessions/{sess_id}")
    assert res.status_code == 200
    assert fake_db.tables["cardio_sessions"] == []


@pytest.mark.asyncio
async def test_get_cardio_sessions_reads_legacy_nulls_and_orders_date_then_created_at(client, fake_db, monkeypatch):
    fixed_now = datetime(2026, 12, 14, 12, 0, 0, tzinfo=timezone.utc)
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_now)

    fake_db.table("cardio_sessions").insert([
        {
            "id": str(uuid.uuid4()),
            "user_id": "user-a",
            "type": "jogging",
            "activity_type": None,
            "intensity": None,
            "duration_minutes": 25,
            "date": "2026-12-13",
            "created_at": "2026-12-14T23:00:00+00:00",
        },
        {
            "id": str(uuid.uuid4()),
            "user_id": "user-a",
            "type": "running",
            "activity_type": "running",
            "intensity": "moderate",
            "duration_minutes": 30,
            "date": "2026-12-14",
            "created_at": "2026-12-14T07:00:00+00:00",
        },
        {
            "id": str(uuid.uuid4()),
            "user_id": "user-a",
            "type": "walking",
            "activity_type": "walking",
            "intensity": "low",
            "duration_minutes": 20,
            "date": "2026-12-14",
            "created_at": "2026-12-14T11:00:00+00:00",
        },
    ])

    res = await client.get("/api/cardio/sessions?days=7")
    assert res.status_code == 200
    items = res.json()
    assert [(s["date"], s["duration_minutes"]) for s in items] == [
        ("2026-12-14", 20),
        ("2026-12-14", 30),
        ("2026-12-13", 25),
    ]
    assert items[2]["activity_type"] is None
    assert items[2]["intensity"] is None
    assert all("type" not in s for s in items)


@pytest.mark.asyncio
async def test_steps_upsert_per_user_and_day(client, as_user, fake_db):
    as_user("user-a")
    r1 = await client.post("/api/cardio/steps", json={"step_count": 5000, "date": "2026-12-14"})
    assert r1.status_code == 200
    r2 = await client.post("/api/cardio/steps", json={"step_count": 8500, "date": "2026-12-14"})
    assert r2.status_code == 200
    assert r2.json()["step_count"] == 8500

    as_user("user-b")
    r3 = await client.post("/api/cardio/steps", json={"step_count": 3000, "date": "2026-12-14"})
    assert r3.status_code == 200

    rows_a = [r for r in fake_db.tables["steps"] if r["user_id"] == "user-a"]
    assert len(rows_a) == 1
    assert rows_a[0]["step_count"] == 8500
    assert len(fake_db.tables["steps"]) == 2


# --- Local-day windows across timezones ---

@pytest.mark.asyncio
@pytest.mark.parametrize(
    "tz,fixed_utc,local_today_str,first_day_str,day_before_str,next_day_str",
    [
        # 2026-03-01 20:00 UTC -> Asia/Kolkata (+5:30) is 2026-03-02 01:30
        # 7-day window lower bound: 2026-02-24 (2026-02-23 excluded; next day 2026-03-03 included)
        ("Asia/Kolkata", datetime(2026, 3, 1, 20, 0, 0, tzinfo=timezone.utc), "2026-03-02", "2026-02-24", "2026-02-23", "2026-03-03"),
        # 2026-03-02 03:00 UTC -> America/Los_Angeles (-8:00) is 2026-03-01 19:00
        # 7-day window lower bound: 2026-02-23 (2026-02-22 excluded; next day 2026-03-02 included)
        ("America/Los_Angeles", datetime(2026, 3, 2, 3, 0, 0, tzinfo=timezone.utc), "2026-03-01", "2026-02-23", "2026-02-22", "2026-03-02"),
        # Same moment 2026-03-02 03:00 UTC -> UTC is 2026-03-02
        # 7-day window lower bound: 2026-02-24 (2026-02-23 excluded; next day 2026-03-03 included)
        ("UTC", datetime(2026, 3, 2, 3, 0, 0, tzinfo=timezone.utc), "2026-03-02", "2026-02-24", "2026-02-23", "2026-03-03"),
    ],
)
async def test_cardio_and_steps_7_day_window_respects_timezone(
    client, fake_db, monkeypatch, tz, fixed_utc, local_today_str, first_day_str, day_before_str, next_day_str
):
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": tz})
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)

    for day in [day_before_str, first_day_str, local_today_str, next_day_str]:
        await client.post("/api/cardio/sessions", json=_valid_session(date=day))
        await client.post("/api/cardio/steps", json={"step_count": 4000, "date": day})

    sess_res = await client.get("/api/cardio/sessions?days=7")
    assert sess_res.status_code == 200
    assert [s["date"] for s in sess_res.json()] == [next_day_str, local_today_str, first_day_str]

    steps_res = await client.get("/api/cardio/steps?days=7")
    assert steps_res.status_code == 200
    assert [s["date"] for s in steps_res.json()] == [next_day_str, local_today_str, first_day_str]


@pytest.mark.asyncio
async def test_cardio_and_steps_return_entry_one_day_after_server_local_today(client, monkeypatch):
    # No profile row -> defaults to UTC (2026-03-02), while phone is on 2026-03-03
    fixed_utc = datetime(2026, 3, 2, 22, 0, 0, tzinfo=timezone.utc)
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)

    next_day = "2026-03-03"
    await client.post("/api/cardio/sessions", json=_valid_session(date=next_day))
    await client.post("/api/cardio/steps", json={"step_count": 6500, "date": next_day})

    sess_res = await client.get("/api/cardio/sessions?days=7")
    assert sess_res.status_code == 200
    assert [s["date"] for s in sess_res.json()] == [next_day]

    steps_res = await client.get("/api/cardio/steps?days=7")
    assert steps_res.status_code == 200
    assert [s["date"] for s in steps_res.json()] == [next_day]


@pytest.mark.asyncio
async def test_cardio_window_days_1_and_missing_profile_defaults_to_utc(client, fake_db, monkeypatch):
    fixed_utc = datetime(2026, 3, 2, 3, 0, 0, tzinfo=timezone.utc)
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)

    # No profile row -> UTC -> today is 2026-03-02
    await client.post("/api/cardio/sessions", json=_valid_session(date="2026-03-01"))
    await client.post("/api/cardio/sessions", json=_valid_session(date="2026-03-02"))

    res = await client.get("/api/cardio/sessions?days=1")
    assert res.status_code == 200
    assert [s["date"] for s in res.json()] == ["2026-03-02"]


@pytest.mark.asyncio
async def test_cardio_days_400_and_pages_over_1000_sessions(client, fake_db, monkeypatch):
    from datetime import date as date_type, timedelta

    fixed_utc = datetime(2026, 12, 22, 12, 0, 0, tzinfo=timezone.utc)
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})

    # 350 days * 3 sessions = 1050 sessions
    start = date_type(2026, 12, 22) - timedelta(days=349)
    for d_idx in range(350):
        day_str = (start + timedelta(days=d_idx)).isoformat()
        for s_idx in range(3):
            fake_db.table("cardio_sessions").insert({
                "id": str(uuid.uuid4()),
                "user_id": "user-a",
                "type": "running",
                "activity_type": "running",
                "intensity": "moderate",
                "duration_minutes": 30,
                "date": day_str,
            })

    res_sessions = await client.get("/api/cardio/sessions?days=400")
    assert res_sessions.status_code == 200
    assert len(res_sessions.json()) == 1050

    res_steps = await client.get("/api/cardio/steps?days=400")
    assert res_steps.status_code == 200
    assert res_steps.json() == []


@pytest.mark.asyncio
async def test_cardio_steps_pages_over_1000_rows(client, fake_db, monkeypatch):
    from datetime import date as date_type, timedelta

    fixed_utc = datetime(2026, 12, 22, 12, 0, 0, tzinfo=timezone.utc)
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})

    # Future rows have no upper bound, so we can exceed 1000 inside days=400 window
    start = date_type(2026, 12, 22) - timedelta(days=300)
    for i in range(1050):
        fake_db.table("steps").insert({
            "id": str(uuid.uuid4()),
            "user_id": "user-a",
            "step_count": 5000 + i,
            "date": (start + timedelta(days=i)).isoformat(),
        })

    res = await client.get("/api/cardio/steps?days=400")
    assert res.status_code == 200
    assert len(res.json()) == 1050
