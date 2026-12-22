import pytest
from backend.services.workout_stats import HistoryPoint, estimate_1rm, mark_prs, session_volume


def test_estimate_1rm():
    # Epley formula: weight * (1 + reps / 30) for reps > 1, rounded to 2 places
    assert estimate_1rm(100.0, 5) == 116.67
    # For reps <= 1, returns weight
    assert estimate_1rm(100.0, 1) == 100.0
    assert estimate_1rm(100.0, 0) == 100.0
    assert estimate_1rm(82.5, 8) == round(82.5 * (1 + 8 / 30), 2)


def test_session_volume():
    sets = [
        {"reps": 10, "weight_kg": 50.0},
        {"reps": 8, "weight_kg": 60.0},
        {"reps": 5, "weight_kg": 70.0},
    ]
    assert session_volume(sets) == 10 * 50.0 + 8 * 60.0 + 5 * 70.0  # 500 + 480 + 350 = 1330.0

    # Handles empty sets
    assert session_volume([]) == 0.0

    # Handles None or missing
    assert session_volume([{"reps": None, "weight_kg": 50.0}]) == 0.0


def test_mark_prs_flags_strictly_increasing_points():
    points = [
        HistoryPoint(session_id="s1", local_date="2026-01-01", top_weight_kg=100.0, top_reps=1, est_1rm_kg=100.0, volume_kg=100.0, is_pr=False),
        HistoryPoint(session_id="s2", local_date="2026-01-05", top_weight_kg=95.0, top_reps=1, est_1rm_kg=95.0, volume_kg=95.0, is_pr=False),
        HistoryPoint(session_id="s3", local_date="2026-01-10", top_weight_kg=100.0, top_reps=1, est_1rm_kg=100.0, volume_kg=100.0, is_pr=False),
        HistoryPoint(session_id="s4", local_date="2026-01-15", top_weight_kg=105.0, top_reps=1, est_1rm_kg=105.0, volume_kg=105.0, is_pr=False),
        HistoryPoint(session_id="s5", local_date="2026-01-20", top_weight_kg=100.0, top_reps=5, est_1rm_kg=116.67, volume_kg=500.0, is_pr=False),
        HistoryPoint(session_id="s6", local_date="2026-01-25", top_weight_kg=105.0, top_reps=4, est_1rm_kg=116.0, volume_kg=420.0, is_pr=False),
    ]

    result = mark_prs(points)
    pr_flags = [p.is_pr for p in result]
    # Point 1 (100.0) -> False (first session has no earlier session to beat)
    # Point 2 (95.0) -> False
    # Point 3 (100.0) -> False (equal to prior max, not strictly greater)
    # Point 4 (105.0) -> True (105.0 > 100.0)
    # Point 5 (116.67) -> True (116.67 > 105.0)
    # Point 6 (116.0) -> False (116.0 < 116.67)
    assert pr_flags == [False, False, False, True, True, False]


def test_mark_prs_handles_zero_kg_and_empty():
    assert mark_prs([]) == []
    points = [
        HistoryPoint(session_id="z1", local_date="2026-01-01", top_weight_kg=0.0, top_reps=10, est_1rm_kg=0.0, volume_kg=0.0),
        HistoryPoint(session_id="z2", local_date="2026-01-05", top_weight_kg=0.0, top_reps=12, est_1rm_kg=0.0, volume_kg=0.0),
        HistoryPoint(session_id="z3", local_date="2026-01-10", top_weight_kg=5.0, top_reps=10, est_1rm_kg=6.67, volume_kg=50.0),
    ]
    assert [p.is_pr for p in mark_prs(points)] == [False, False, True]
