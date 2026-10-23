from datetime import datetime, timedelta, timezone
from backend.schemas.common import MuscleGroup

BASE_RECOVERY_HOURS: dict[str, int] = {
    "chest": 48,
    "back": 48,
    "lats": 48,
    "traps": 48,
    "shoulders": 48,
    "rear_delts": 48,
    "lower_back": 48,
    "glutes": 48,
    "quads": 72,
    "hamstrings": 72,
    "biceps": 24,
    "triceps": 24,
    "forearms": 24,
    "abs": 24,
    "obliques": 24,
    "calves": 24,
}

RPE_DESCRIPTORS: dict[int, str] = {
    1: "Barely There",
    2: "Very Easy",
    3: "Easy",
    4: "Moderate",
    5: "Steady Work",
    6: "Challenging",
    7: "Hard",
    8: "Very Hard",
    9: "Max Effort",
    10: "All Out",
}


def get_rpe_descriptor(rpe: int) -> str:
    """Returns the descriptive label for a given RPE 1-10."""
    return RPE_DESCRIPTORS.get(rpe, "Hard")


def get_rpe_multiplier(rpe: int) -> float:
    if rpe <= 3:
        return 0.5
    elif rpe <= 5:
        return 0.85
    elif rpe <= 7:
        return 1.0
    elif rpe == 8:
        return 1.2
    elif rpe == 9:
        return 1.4
    else:
        return 1.6


def calculate_recovery(
    muscle_group: MuscleGroup | str,
    rpe: int,
    session_end: datetime,
) -> tuple[float, datetime]:
    """Calculates effective recovery hours and full_recovery_at anchored on session_end.

    Returns:
        tuple[float, datetime]: (effective_hours, full_recovery_at)
    """
    key = muscle_group.value if hasattr(muscle_group, "value") else str(muscle_group)
    muscle_key = key.lower().strip()
    base_hours = BASE_RECOVERY_HOURS.get(muscle_key, 48)
    multiplier = get_rpe_multiplier(rpe)
    effective_hours = round(base_hours * multiplier, 2)

    if session_end.tzinfo is None:
        end_utc = session_end.replace(tzinfo=timezone.utc)
    else:
        end_utc = session_end.astimezone(timezone.utc)

    full_recovery_at = end_utc + timedelta(hours=effective_hours)
    return effective_hours, full_recovery_at


def calculate_recovery_hours(muscle_group: str, rpe: int) -> tuple[float, datetime]:
    """Backward compatibility wrapper using current time."""
    return calculate_recovery(muscle_group, rpe, datetime.now(timezone.utc))
