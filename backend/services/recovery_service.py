from datetime import datetime, timedelta, timezone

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

def calculate_recovery_hours(muscle_group: str, rpe: int) -> tuple[float, datetime]:
    """
    Given a muscle group and workout RPE, calculate the recovery timeline.
    Returns: (effective_recovery_hours, full_recovery_at_datetime_utc)
    """
    muscle_key = muscle_group.lower().strip()
    base_hours = BASE_RECOVERY_HOURS.get(muscle_key, 48)
    multiplier = get_rpe_multiplier(rpe)
    effective_hours = base_hours * multiplier
    full_recovery_at = datetime.now(tz=timezone.utc) + timedelta(hours=effective_hours)
    return effective_hours, full_recovery_at
