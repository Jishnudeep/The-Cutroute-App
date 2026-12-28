from typing import Any
from pydantic import BaseModel, field_validator


class HistorySetOut(BaseModel):
    set_number: int
    drop_index: int = 0
    reps: int
    weight_kg: float

    @field_validator("drop_index", mode="before")
    @classmethod
    def _default_drop_index(cls, value: int | None) -> int:
        return 0 if value is None else value


class HistoryPoint(BaseModel):
    session_id: str
    local_date: str
    top_weight_kg: float
    top_reps: int
    est_1rm_kg: float
    volume_kg: float
    is_pr: bool = False
    sets: list[HistorySetOut] = []


def estimate_1rm(weight_kg: float, reps: int) -> float:
    """Calculates estimated 1RM using the Epley formula: weight * (1 + reps / 30).
    For reps <= 1, returns the weight itself.
    Rounded to 2 decimal places.
    """
    if reps <= 1:
        return round(float(weight_kg), 2)
    return round(float(weight_kg) * (1.0 + reps / 30.0), 2)


def session_volume(sets: list[dict[str, Any]]) -> float:
    """Computes total volume (sum of reps * weight_kg) for a list of sets."""
    total = 0.0
    for s in sets:
        reps = s.get("reps")
        weight = s.get("weight_kg")
        if reps is not None and weight is not None:
            total += float(reps) * float(weight)
    return round(total, 2)


def filter_counted_sessions_and_sets(
    sessions: list[dict[str, Any]],
    sets: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], dict[str, list[dict[str, Any]]]]:
    """Return completed sessions that have >= 1 completed set, and those sets by session id."""
    completed_sessions = [s for s in sessions if s.get("status") == "completed"]
    completed_ids = {str(s["id"]) for s in completed_sessions}

    sets_by_session: dict[str, list[dict[str, Any]]] = {}
    for s in sets:
        if s.get("completed") is not True:
            continue
        sid = str(s.get("session_id") or "")
        if sid in completed_ids:
            sets_by_session.setdefault(sid, []).append(s)

    active_sessions = [s for s in completed_sessions if sets_by_session.get(str(s["id"]))]
    return active_sessions, sets_by_session


def top_weight_and_reps(sets: list[dict[str, Any]]) -> tuple[float, int]:
    """Return (heaviest weight_kg, highest reps) across a session's sets for one exercise."""
    top_weight = max((float(s.get("weight_kg") or 0.0) for s in sets), default=0.0)
    top_reps = max((int(s.get("reps") or 0) for s in sets), default=0)
    return top_weight, top_reps


def mark_prs(points: list[HistoryPoint]) -> list[HistoryPoint]:
    """Marks points as personal records (PRs) when est_1rm_kg strictly beats every earlier point.

    The first point is never a PR because there is no earlier session to beat.
    """
    max_1rm: float | None = None
    result: list[HistoryPoint] = []
    for p in points:
        point = p.model_copy()
        if max_1rm is not None and point.est_1rm_kg > max_1rm:
            point.is_pr = True
            max_1rm = point.est_1rm_kg
        else:
            point.is_pr = False
            if max_1rm is None:
                max_1rm = point.est_1rm_kg
        result.append(point)
    return result
