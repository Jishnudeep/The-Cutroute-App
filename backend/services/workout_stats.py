from typing import Any
from pydantic import BaseModel


class HistorySetOut(BaseModel):
    set_number: int
    reps: int
    weight_kg: float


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
