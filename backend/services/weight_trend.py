from datetime import date, timedelta
from typing import Any

from backend.schemas.weight import (
    WeightChangeOut,
    WeightPaceOut,
    WeightProjectionOut,
    WeightTrendOut,
    WeightTrendPointOut,
)

DEFAULT_ALPHA = 0.1
DEFAULT_BETA = 0.1
_INIT_WINDOW_DAYS = 14
_INIT_MIN_COUNT = 3
_INIT_MIN_SPAN_DAYS = 7
_STALE_DAYS = 14
_RATE_WINDOW_DAYS = 30
_RATE_MIN_COUNT = 3
_RATE_MIN_SPAN_DAYS = 10
_RATE_LOOKBACK_DAYS = 14
_CHANGE_PERIODS = (7, 14, 30, 90)
_LOSE_GOALS = frozenset({"lose_fat", "lose_weight"})
_GAIN_GOAL = "hypertrophy"
_MIN_PROJECTION_RATE_KG_PER_WEEK = 0.05
_MAX_PROJECTION_DAYS = 730


def _clean_zero(val: float) -> float:
    return 0.0 if val == 0 else val


def _parse_date(val: date | str) -> date:
    if isinstance(val, date):
        return val
    return date.fromisoformat(str(val))


def _fit_initial_line(xs: list[float], ys: list[float]) -> tuple[float, float]:
    """Ordinary least squares fit y = intercept + slope * x."""
    n = len(xs)
    mean_x = sum(xs) / n
    mean_y = sum(ys) / n
    num = sum((x - mean_x) * (y - mean_y) for x, y in zip(xs, ys))
    den = sum((x - mean_x) ** 2 for x in xs)
    if den == 0:
        return ys[0], 0.0
    slope = num / den
    intercept = mean_y - slope * mean_x
    return intercept, slope


def _interpolate_trend(dated_trends: list[tuple[date, float]], target_date: date) -> float:
    """Linearly interpolate trend at target_date (assumes target_date within bounds)."""
    if target_date <= dated_trends[0][0]:
        return dated_trends[0][1]
    if target_date >= dated_trends[-1][0]:
        return dated_trends[-1][1]

    for i in range(1, len(dated_trends)):
        d_prev, t_prev = dated_trends[i - 1]
        d_curr, t_curr = dated_trends[i]
        if target_date == d_curr:
            return t_curr
        if d_prev <= target_date <= d_curr:
            span = (d_curr - d_prev).days
            if span <= 0:
                return t_curr
            frac = (target_date - d_prev).days / span
            return t_prev + frac * (t_curr - t_prev)

    return dated_trends[-1][1]


def compute_weight_trend(
    weigh_ins: list[dict[str, Any]],
    *,
    today: date,
    goal: str | None = None,
    target_weight_kg: float | None = None,
    maintenance_calories: int | None = None,
    daily_calorie_target: int | None = None,
    alpha: float = DEFAULT_ALPHA,
    beta: float = DEFAULT_BETA,
) -> WeightTrendOut:
    """Pure computation of Holt's gap-aware weight trend and derived metrics."""
    parsed: list[tuple[date, float]] = []
    for row in weigh_ins:
        d = row.get("date")
        w = row.get("weight_kg")
        if d is None or w is None:
            continue
        parsed.append((_parse_date(d), float(w)))

    parsed.sort(key=lambda item: item[0])

    if not parsed:
        if target_weight_kg is None:
            proj = WeightProjectionOut(date=None, reason="no_target", weigh_ins_needed=0, days_needed=0)
        else:
            proj = WeightProjectionOut(
                date=None,
                reason="need_weigh_ins",
                weigh_ins_needed=_RATE_MIN_COUNT,
                days_needed=0,
            )
        return WeightTrendOut(
            points=[],
            trend_kg=None,
            latest_weight_kg=None,
            latest_date=None,
            stale=False,
            average_7d_kg=None,
            weekly_rate_kg=None,
            changes=[],
            target_weight_kg=target_weight_kg,
            to_target_kg=None,
            target_reached=False,
            pace=None,
            projection=proj,
        )

    first_date, first_weight = parsed[0]
    init_cutoff = first_date + timedelta(days=_INIT_WINDOW_DAYS - 1)
    init_pts = [(d, w) for d, w in parsed if d <= init_cutoff]

    if len(init_pts) >= _INIT_MIN_COUNT and (init_pts[-1][0] - init_pts[0][0]).days >= _INIT_MIN_SPAN_DAYS:
        xs = [float((d - first_date).days) for d, _ in init_pts]
        ys = [w for _, w in init_pts]
        level, slope = _fit_initial_line(xs, ys)
    else:
        level = first_weight
        slope = 0.0

    dated_trends: list[tuple[date, float]] = [(first_date, level)]
    for i in range(1, len(parsed)):
        d_prev = parsed[i - 1][0]
        d_curr, w_curr = parsed[i]
        gap = (d_curr - d_prev).days
        if gap <= 0:
            # Guard against duplicate dates if passed directly to the pure function.
            a_d = alpha
            level = a_d * w_curr + (1.0 - a_d) * level
        else:
            pred = level + slope * gap
            a_d = 1.0 - (1.0 - alpha) ** gap
            b_d = 1.0 - (1.0 - beta) ** gap
            new_level = a_d * w_curr + (1.0 - a_d) * pred
            new_slope = b_d * ((new_level - level) / gap) + (1.0 - b_d) * slope
            level = new_level
            slope = new_slope
        dated_trends.append((d_curr, level))

    points = [
        WeightTrendPointOut(
            date=d.isoformat(),
            weight_kg=round(w, 2),
            trend_kg=_clean_zero(round(t, 2)),
        )
        for (d, w), (_, t) in zip(parsed, dated_trends)
    ]

    latest_date, latest_weight = parsed[-1]
    latest_trend_raw = dated_trends[-1][1]
    trend_kg = _clean_zero(round(latest_trend_raw, 1))
    stale = (today - latest_date).days > _STALE_DAYS

    # 7-day rolling mean ending on latest_date (skipped when stale)
    average_7d_kg: float | None = None
    if not stale:
        avg_start = latest_date - timedelta(days=6)
        avg_weights = [w for d, w in parsed if avg_start <= d <= latest_date]
        if avg_weights:
            average_7d_kg = _clean_zero(round(sum(avg_weights) / len(avg_weights), 1))

    # Changes over 7, 14, 30, 90 days ending on latest_date (skipped when stale)
    changes: list[WeightChangeOut] = []
    if not stale:
        for period in _CHANGE_PERIODS:
            t_date = latest_date - timedelta(days=period)
            if first_date <= t_date and any(t_date <= d != latest_date for d, _ in parsed):
                past_trend = _interpolate_trend(dated_trends, t_date)
                change = _clean_zero(round(latest_trend_raw - past_trend, 1))
                changes.append(WeightChangeOut(days=period, change_kg=change))

    # Enough-data check for weekly rate (30-day window ending on latest_date)
    rate_window_start = latest_date - timedelta(days=_RATE_WINDOW_DAYS - 1)
    recent_30d = [(d, w) for d, w in parsed if rate_window_start <= d <= latest_date]
    recent_count = len(recent_30d)
    recent_span = (recent_30d[-1][0] - recent_30d[0][0]).days if recent_count >= 2 else 0
    enough_data = recent_count >= _RATE_MIN_COUNT and recent_span >= _RATE_MIN_SPAN_DAYS

    weekly_rate_kg: float | None = None
    if not stale and enough_data:
        rate_start = max(first_date, latest_date - timedelta(days=_RATE_LOOKBACK_DAYS))
        rate_days = (latest_date - rate_start).days
        if rate_days > 0:
            start_trend = _interpolate_trend(dated_trends, rate_start)
            weekly_rate_kg = _clean_zero(round((latest_trend_raw - start_trend) / rate_days * 7.0, 2))

    # Target distance and reached status (compared against 1-decimal trend_kg)
    to_target_kg: float | None = None
    target_reached = False
    if target_weight_kg is not None:
        if goal in _LOSE_GOALS:
            target_reached = trend_kg <= target_weight_kg
            to_target_kg = 0.0 if target_reached else _clean_zero(round(trend_kg - target_weight_kg, 1))
        elif goal == _GAIN_GOAL:
            target_reached = trend_kg >= target_weight_kg
            to_target_kg = 0.0 if target_reached else _clean_zero(round(target_weight_kg - trend_kg, 1))
        else:
            if trend_kg == target_weight_kg:
                target_reached = True
                to_target_kg = 0.0
            else:
                to_target_kg = _clean_zero(round(abs(trend_kg - target_weight_kg), 1))

    # Pace against calorie plan
    pace: WeightPaceOut | None = None
    if (
        goal in _LOSE_GOALS or goal == _GAIN_GOAL
    ) and maintenance_calories is not None and daily_calorie_target is not None:
        planned = _clean_zero(round((daily_calorie_target - maintenance_calories) * 7.0 / 7700.0, 2))
        is_lose = goal in _LOSE_GOALS
        valid_direction = (planned < 0) if is_lose else (planned > 0)
        if valid_direction:
            status: str | None = None
            if not stale and weekly_rate_kg is not None:
                sign = -1.0 if is_lose else 1.0
                planned_speed = sign * planned
                actual_speed = sign * weekly_rate_kg
                tol = max(0.1, 0.25 * planned_speed)
                if abs(actual_speed - planned_speed) <= tol:
                    status = "on_pace"
                elif actual_speed > planned_speed + tol:
                    status = "ahead"
                else:
                    status = "behind"
            pace = WeightPaceOut(status=status, planned_weekly_rate_kg=planned)

    # Projection date or first applicable reason
    if stale:
        projection = WeightProjectionOut(date=None, reason="stale", weigh_ins_needed=0, days_needed=0)
    elif target_weight_kg is None:
        projection = WeightProjectionOut(date=None, reason="no_target", weigh_ins_needed=0, days_needed=0)
    elif target_reached:
        projection = WeightProjectionOut(date=None, reason="reached", weigh_ins_needed=0, days_needed=0)
    elif recent_count < _RATE_MIN_COUNT:
        projection = WeightProjectionOut(
            date=None,
            reason="need_weigh_ins",
            weigh_ins_needed=_RATE_MIN_COUNT - recent_count,
            days_needed=0,
        )
    elif recent_span < _RATE_MIN_SPAN_DAYS:
        projection = WeightProjectionOut(
            date=None,
            reason="need_days",
            weigh_ins_needed=0,
            days_needed=_RATE_MIN_SPAN_DAYS - recent_span,
        )
    elif weekly_rate_kg is None:
        projection = WeightProjectionOut(date=None, reason="not_heading", weigh_ins_needed=0, days_needed=0)
    else:
        diff = target_weight_kg - trend_kg
        rate_toward = weekly_rate_kg if diff > 0 else -weekly_rate_kg
        if rate_toward < _MIN_PROJECTION_RATE_KG_PER_WEEK:
            projection = WeightProjectionOut(
                date=None,
                reason="not_heading",
                weigh_ins_needed=0,
                days_needed=0,
            )
        else:
            proj_days = (diff / weekly_rate_kg) * 7.0
            if proj_days > _MAX_PROJECTION_DAYS:
                projection = WeightProjectionOut(
                    date=None,
                    reason="too_far",
                    weigh_ins_needed=0,
                    days_needed=0,
                )
            else:
                proj_date = latest_date + timedelta(days=round(proj_days))
                projection = WeightProjectionOut(
                    date=proj_date.isoformat(),
                    reason=None,
                    weigh_ins_needed=0,
                    days_needed=0,
                )

    return WeightTrendOut(
        points=points,
        trend_kg=trend_kg,
        latest_weight_kg=round(latest_weight, 1),
        latest_date=latest_date.isoformat(),
        stale=stale,
        average_7d_kg=average_7d_kg,
        weekly_rate_kg=weekly_rate_kg,
        changes=changes,
        target_weight_kg=target_weight_kg,
        to_target_kg=to_target_kg,
        target_reached=target_reached,
        pace=pace,
        projection=projection,
    )
