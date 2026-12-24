from datetime import date, datetime, timedelta, timezone
import pytest
from httpx import ASGITransport, AsyncClient

from backend.main import app
from backend.services import dates as dates_service
from backend.services.weight_trend import compute_weight_trend


def _make_daily(start: date, weights: list[float]) -> list[dict]:
    return [
        {"date": (start + timedelta(days=i)).isoformat(), "weight_kg": round(w, 2)}
        for i, w in enumerate(weights)
    ]


# --- Pure Holt's trend tests (all 6 required simulations) ---


def test_trend_pure_linear_cut_within_0_1_kg_from_day_21():
    start = date(2026, 9, 1)
    # 0.5 kg/week cut over 90 daily weigh-ins
    true_weights = [90.0 - (0.5 / 7.0) * i for i in range(90)]
    weigh_ins = _make_daily(start, true_weights)
    today = start + timedelta(days=89)

    res = compute_weight_trend(weigh_ins, today=today, goal="lose_fat", target_weight_kg=80.0)
    assert len(res.points) == 90
    for i in range(20, 90):
        err = abs(res.points[i].trend_kg - true_weights[i])
        assert err <= 0.1, f"Day {i}: trend={res.points[i].trend_kg}, true={true_weights[i]}, err={err}"
    assert res.weekly_rate_kg is not None
    assert abs(res.weekly_rate_kg - (-0.5)) <= 0.05


def test_trend_repeating_noise_within_0_3_kg():
    start = date(2026, 9, 1)
    pattern = [0.6, -0.4, 0.2, -0.6, 0.5, -0.3, 0.0]
    true_weights = [90.0 - (0.5 / 7.0) * i for i in range(90)]
    noisy_weights = [true_weights[i] + pattern[i % len(pattern)] for i in range(90)]
    weigh_ins = _make_daily(start, noisy_weights)
    today = start + timedelta(days=89)

    res = compute_weight_trend(weigh_ins, today=today, goal="lose_fat")
    for i in range(20, 90):
        err = abs(res.points[i].trend_kg - true_weights[i])
        assert err <= 0.3, f"Day {i}: trend={res.points[i].trend_kg}, true={true_weights[i]}, err={err}"


def test_trend_single_spike_moves_less_than_0_3_kg():
    start = date(2026, 9, 1)
    true_weights = [90.0 - (0.5 / 7.0) * i for i in range(90)]
    spiked = list(true_weights)
    spiked[50] += 1.5
    today = start + timedelta(days=89)

    base = compute_weight_trend(_make_daily(start, true_weights), today=today)
    with_spike = compute_weight_trend(_make_daily(start, spiked), today=today)
    delta = abs(with_spike.points[50].trend_kg - base.points[50].trend_kg)
    assert delta < 0.3, f"Spike moved trend by {delta} kg"


def test_trend_60_days_cut_then_30_flat_ends_within_0_3_kg():
    start = date(2026, 9, 1)
    plateau = 90.0 - (0.5 / 7.0) * 59
    true_weights = [90.0 - (0.5 / 7.0) * i for i in range(60)] + [plateau] * 30
    today = start + timedelta(days=89)

    res = compute_weight_trend(_make_daily(start, true_weights), today=today)
    err = abs(res.points[-1].trend_kg - plateau)
    assert err <= 0.3, f"End error {err}: trend={res.points[-1].trend_kg}, plateau={plateau}"


def test_trend_every_third_day_ends_within_0_2_kg():
    start = date(2026, 9, 1)
    weigh_ins = [
        {"date": (start + timedelta(days=i)).isoformat(), "weight_kg": round(90.0 - (0.5 / 7.0) * i, 2)}
        for i in range(0, 90, 3)
    ]
    last_day = (90 - 1) // 3 * 3
    true_end = 90.0 - (0.5 / 7.0) * last_day
    today = start + timedelta(days=last_day)

    res = compute_weight_trend(weigh_ins, today=today)
    err = abs(res.points[-1].trend_kg - true_end)
    assert err <= 0.2, f"End error {err}: trend={res.points[-1].trend_kg}, true={true_end}"


def test_trend_flat_series_gives_flat_trend_and_zero_rate():
    start = date(2026, 10, 1)
    weigh_ins = _make_daily(start, [80.0] * 40)
    today = start + timedelta(days=39)

    res = compute_weight_trend(weigh_ins, today=today)
    assert res.trend_kg == 80.0
    assert res.weekly_rate_kg == 0.0
    assert all(p.trend_kg == 80.0 for p in res.points)
    assert all(c.change_kg == 0.0 for c in res.changes)


# --- Pure edge cases: empty, stale, changes, rate, target, pace, projection ---


def test_trend_empty_weigh_ins():
    res = compute_weight_trend([], today=date(2026, 12, 22))
    assert res.points == []
    assert res.trend_kg is None
    assert res.latest_weight_kg is None
    assert res.latest_date is None
    assert res.stale is False
    assert res.average_7d_kg is None
    assert res.weekly_rate_kg is None
    assert res.changes == []
    assert res.target_weight_kg is None
    assert res.to_target_kg is None
    assert res.target_reached is False
    assert res.pace is None
    assert res.projection.date is None
    assert res.projection.reason == "no_target"


def test_trend_empty_with_target_gives_need_weigh_ins_3():
    res = compute_weight_trend([], today=date(2026, 12, 22), goal="lose_fat", target_weight_kg=75.0)
    assert res.points == []
    assert res.trend_kg is None
    assert res.to_target_kg is None
    assert res.pace is None
    assert res.projection.date is None
    assert res.projection.reason == "need_weigh_ins"
    assert res.projection.weigh_ins_needed == 3
    assert res.projection.days_needed == 0


def test_trend_stale_clears_rate_avg_changes_pace_status_and_projection():
    start = date(2026, 10, 1)
    weigh_ins = _make_daily(start, [85.0 - (0.5 / 7.0) * i for i in range(30)])
    latest = start + timedelta(days=29)
    # 15 days after latest -> stale
    res = compute_weight_trend(
        weigh_ins,
        today=latest + timedelta(days=15),
        goal="lose_fat",
        target_weight_kg=75.0,
        maintenance_calories=2500,
        daily_calorie_target=1950,
    )
    assert res.stale is True
    assert res.trend_kg is not None
    assert res.latest_weight_kg is not None
    assert res.latest_date == latest.isoformat()
    assert res.average_7d_kg is None
    assert res.weekly_rate_kg is None
    assert res.changes == []
    assert res.pace is not None
    assert res.pace.status is None
    assert res.pace.planned_weekly_rate_kg == -0.5
    assert res.projection.date is None
    assert res.projection.reason == "stale"

    # Exactly 14 days after latest -> NOT stale
    res_14 = compute_weight_trend(
        weigh_ins,
        today=latest + timedelta(days=14),
        goal="lose_fat",
        target_weight_kg=75.0,
    )
    assert res_14.stale is False
    assert res_14.weekly_rate_kg is not None


def test_trend_changes_require_covering_history_and_interior_point():
    # Two points 30 days apart: first on day 0, latest on day 30.
    # No weigh-in besides latest is dated >= latest - 7 or >= latest - 14.
    # For 30 days: first <= latest - 30, and first != latest is >= latest - 30 -> INCLUDED.
    weigh_ins = [
        {"date": "2026-11-01", "weight_kg": 82.0},
        {"date": "2026-12-01", "weight_kg": 80.0},
    ]
    res = compute_weight_trend(weigh_ins, today=date(2026, 12, 1))
    assert [c.days for c in res.changes] == [30]
    assert res.changes[0].change_kg == -0.2 or res.changes[0].change_kg < 0


def test_trend_pace_statuses_and_wrong_side_of_zero():
    start = date(2026, 11, 1)
    # 0.5 kg/wk cut planned: (1950 - 2500) * 7 / 7700 = -0.5
    on_pace_w = [85.0 - (0.5 / 7.0) * i for i in range(30)]
    ahead_w = [85.0 - (0.9 / 7.0) * i for i in range(30)]
    behind_w = [85.0 - (0.1 / 7.0) * i for i in range(30)]
    today = start + timedelta(days=29)

    r_on = compute_weight_trend(
        _make_daily(start, on_pace_w),
        today=today,
        goal="lose_fat",
        maintenance_calories=2500,
        daily_calorie_target=1950,
    )
    assert r_on.pace is not None
    assert r_on.pace.planned_weekly_rate_kg == -0.5
    assert r_on.pace.status == "on_pace"

    r_ahead = compute_weight_trend(
        _make_daily(start, ahead_w),
        today=today,
        goal="lose_fat",
        maintenance_calories=2500,
        daily_calorie_target=1950,
    )
    assert r_ahead.pace is not None and r_ahead.pace.status == "ahead"

    r_behind = compute_weight_trend(
        _make_daily(start, behind_w),
        today=today,
        goal="lose_fat",
        maintenance_calories=2500,
        daily_calorie_target=1950,
    )
    assert r_behind.pace is not None and r_behind.pace.status == "behind"

    # Wrong side of zero for goal -> pace is null
    r_wrong = compute_weight_trend(
        _make_daily(start, on_pace_w),
        today=today,
        goal="lose_fat",
        maintenance_calories=2500,
        daily_calorie_target=2800,
    )
    assert r_wrong.pace is None

    # Maintenance goal -> pace is null
    r_maint = compute_weight_trend(
        _make_daily(start, on_pace_w),
        today=today,
        goal="maintenance",
        maintenance_calories=2500,
        daily_calorie_target=2500,
    )
    assert r_maint.pace is None


def test_trend_projection_reasons():
    today = date(2026, 12, 22)

    # need_weigh_ins: 2 weigh-ins spanning 12 days
    r_need_w = compute_weight_trend(
        [
            {"date": (today - timedelta(days=12)).isoformat(), "weight_kg": 82.0},
            {"date": today.isoformat(), "weight_kg": 81.0},
        ],
        today=today,
        goal="lose_fat",
        target_weight_kg=75.0,
    )
    assert r_need_w.projection.reason == "need_weigh_ins"
    assert r_need_w.projection.weigh_ins_needed == 1

    # need_days: 3 weigh-ins spanning 5 days
    r_need_d = compute_weight_trend(
        [
            {"date": (today - timedelta(days=5)).isoformat(), "weight_kg": 82.0},
            {"date": (today - timedelta(days=2)).isoformat(), "weight_kg": 81.5},
            {"date": today.isoformat(), "weight_kg": 81.0},
        ],
        today=today,
        goal="lose_fat",
        target_weight_kg=75.0,
    )
    assert r_need_d.projection.reason == "need_days"
    assert r_need_d.projection.days_needed == 5

    # reached
    r_reached = compute_weight_trend(
        _make_daily(today - timedelta(days=20), [75.0] * 21),
        today=today,
        goal="lose_fat",
        target_weight_kg=75.0,
    )
    assert r_reached.target_reached is True
    assert r_reached.to_target_kg == 0.0
    assert r_reached.projection.reason == "reached"

    # not_heading (flat with target below)
    r_flat = compute_weight_trend(
        _make_daily(today - timedelta(days=20), [80.0] * 21),
        today=today,
        goal="lose_fat",
        target_weight_kg=75.0,
    )
    assert r_flat.projection.reason == "not_heading"

    # too_far (losing 0.1 kg/wk toward target 20 kg away -> 200 weeks > 2 years)
    slow_cut = _make_daily(today - timedelta(days=29), [85.0 - (0.1 / 7.0) * i for i in range(30)])
    r_far = compute_weight_trend(
        slow_cut,
        today=today,
        goal="lose_fat",
        target_weight_kg=65.0,
    )
    assert r_far.projection.reason == "too_far"

    # Valid projection date
    good_cut = _make_daily(today - timedelta(days=29), [85.0 - (0.5 / 7.0) * i for i in range(30)])
    r_ok = compute_weight_trend(
        good_cut,
        today=today,
        goal="lose_fat",
        target_weight_kg=78.0,
    )
    assert r_ok.projection.reason is None
    assert r_ok.projection.date is not None


def test_trend_average_7d_and_rate_short_history():
    today = date(2026, 12, 22)
    # 12 days of history, daily: 80.0 .. 78.9
    weigh_ins = _make_daily(today - timedelta(days=11), [80.0 - 0.1 * i for i in range(12)])
    res = compute_weight_trend(weigh_ins, today=today)
    # last 7 days ending today: days 5..11
    expected_avg = round(sum(80.0 - 0.1 * i for i in range(5, 12)) / 7.0, 1)
    assert res.average_7d_kg == expected_avg
    assert res.weekly_rate_kg is not None


# --- HTTP endpoint tests ---


@pytest.mark.asyncio
async def test_weight_trend_endpoint_requires_auth_401():
    saved = dict(app.dependency_overrides)
    app.dependency_overrides.clear()
    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as ac:
            res = await ac.get("/api/weight/trend")
        assert res.status_code == 401
    finally:
        app.dependency_overrides.update(saved)


@pytest.mark.asyncio
async def test_weight_trend_endpoint_shape_and_user_isolation(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
        "goal": "lose_fat",
        "target_weight_kg": 78.0,
        "weekly_rate_kg": 0.5,
        "maintenance_calories": 2500,
        "daily_calorie_target": 1950,
    })
    # Another user's row must never appear
    fake_db.table("body_weight_log").insert({
        "user_id": "user-b",
        "date": "2026-12-22",
        "weight_kg": 150.0,
    })
    start = date(2026, 11, 23)
    for i in range(30):
        fake_db.table("body_weight_log").insert({
            "user_id": "user-a",
            "date": (start + timedelta(days=i)).isoformat(),
            "weight_kg": round(85.0 - (0.5 / 7.0) * i, 1),
        })

    res = await client.get("/api/weight/trend")
    assert res.status_code == 200
    body = res.json()
    assert set(body.keys()) == {
        "points",
        "trend_kg",
        "latest_weight_kg",
        "latest_date",
        "stale",
        "average_7d_kg",
        "weekly_rate_kg",
        "changes",
        "target_weight_kg",
        "to_target_kg",
        "target_reached",
        "pace",
        "projection",
    }
    assert len(body["points"]) == 30
    assert body["points"][0]["date"] == "2026-11-23"
    assert body["points"][-1]["date"] == "2026-12-22"
    assert body["latest_weight_kg"] != 150.0
    assert body["stale"] is False
    assert body["target_weight_kg"] == 78.0
    assert body["pace"]["status"] == "on_pace"
    assert body["pace"]["planned_weekly_rate_kg"] == -0.5
    assert body["projection"]["date"] is not None
    assert body["projection"]["reason"] is None


@pytest.mark.asyncio
async def test_weight_trend_endpoint_empty_data(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({
        "id": "user-a",
        "email": "a@example.com",
        "timezone": "UTC",
    })
    res = await client.get("/api/weight/trend")
    assert res.status_code == 200
    body = res.json()
    assert body["points"] == []
    assert body["trend_kg"] is None
    assert body["latest_weight_kg"] is None
    assert body["latest_date"] is None
    assert body["average_7d_kg"] is None
    assert body["weekly_rate_kg"] is None
    assert body["changes"] == []
    assert body["pace"] is None
    assert body["projection"]["date"] is None


@pytest.mark.asyncio
async def test_weight_trend_endpoint_pages_over_1000_rows(client, fake_db, monkeypatch):
    monkeypatch.setattr(dates_service, "utc_now", lambda: datetime(2026, 12, 22, 12, 0, tzinfo=timezone.utc))
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": "UTC"})
    start = date(2026, 12, 22) - timedelta(days=1049)
    for i in range(1050):
        fake_db.table("body_weight_log").insert({
            "user_id": "user-a",
            "date": (start + timedelta(days=i)).isoformat(),
            "weight_kg": 80.0,
        })
    res = await client.get("/api/weight/trend")
    assert res.status_code == 200
    assert len(res.json()["points"]) == 1050


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "tz, fixed_utc, expected_stale",
    [
        # Kolkata 2026-12-22 23:59 -> latest 2026-12-08 is 14 days old (NOT stale)
        ("Asia/Kolkata", datetime(2026, 12, 22, 18, 29, tzinfo=timezone.utc), False),
        # Kolkata 2026-12-23 00:01 -> latest 2026-12-08 is 15 days old (stale!)
        ("Asia/Kolkata", datetime(2026, 12, 22, 18, 31, tzinfo=timezone.utc), True),
        # LA 2026-12-22 23:59 PST (-8) -> UTC 2026-12-23 07:59 -> NOT stale
        ("America/Los_Angeles", datetime(2026, 12, 23, 7, 59, tzinfo=timezone.utc), False),
        # LA 2026-12-23 00:01 PST (-8) -> UTC 2026-12-23 08:01 -> stale!
        ("America/Los_Angeles", datetime(2026, 12, 23, 8, 1, tzinfo=timezone.utc), True),
    ],
)
async def test_weight_trend_stale_flips_at_local_midnight(client, fake_db, monkeypatch, tz, fixed_utc, expected_stale):
    monkeypatch.setattr(dates_service, "utc_now", lambda: fixed_utc)
    fake_db.table("profiles").insert({"id": "user-a", "email": "a@example.com", "timezone": tz})
    fake_db.table("body_weight_log").insert({
        "user_id": "user-a",
        "date": "2026-12-08",
        "weight_kg": 80.0,
    })
    res = await client.get("/api/weight/trend")
    assert res.status_code == 200
    assert res.json()["stale"] is expected_stale
