from collections.abc import Mapping, Sequence
from datetime import datetime, timezone
from typing import Any


def drop_index_of(row: Mapping[str, Any]) -> int:
    """Return a row's drop_index, treating missing or null as 0 (main set)."""
    value = row.get("drop_index")
    if value is None:
        return 0
    return int(value)


def is_main_set(row: Mapping[str, Any]) -> bool:
    """Return True when the row is a main set (drop_index missing, null, or 0)."""
    return drop_index_of(row) == 0


def main_sets_only(rows: Sequence[dict[str, Any]]) -> list[dict[str, Any]]:
    """Filter a list of logged set rows down to main sets only."""
    return [row for row in rows if is_main_set(row)]


def _parse_ts(value: Any) -> float | None:
    if value is None:
        return None
    if isinstance(value, datetime):
        dt = value
    else:
        raw = str(value).replace("Z", "+00:00")
        try:
            dt = datetime.fromisoformat(raw)
        except ValueError:
            return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    else:
        dt = dt.astimezone(timezone.utc)
    return dt.timestamp()


def _exercise_key(row: Mapping[str, Any]) -> tuple[str, str]:
    ex_id = row.get("exercise_id")
    if ex_id is not None:
        return ("id", str(ex_id))
    return ("name", str(row.get("exercise_name") or ""))


def _owner_key(row: Mapping[str, Any]) -> tuple[str, tuple[str, str], int]:
    return (
        str(row.get("session_id") or ""),
        _exercise_key(row),
        int(row.get("set_number") or 0),
    )


def group_dropsets(
    rows: Sequence[dict[str, Any]],
) -> list[tuple[dict[str, Any], list[dict[str, Any]]]]:
    """Group logged set rows into (main_set, drops) pairs.

    A drop belongs to a main set with the same workout, exercise, and set_number.
    When two main sets share that key (for example an exercise appearing twice in
    an old routine), the drop belongs to the latest of those main sets logged at
    or before the drop (falling back to list order when timestamps are missing).
    """
    mains: list[tuple[int, float | None, dict[str, Any]]] = []
    mains_by_key: dict[tuple[str, tuple[str, str], int], list[int]] = {}
    drops_by_main_pos: list[list[tuple[int, float | None, dict[str, Any]]]] = []
    pending_drops: list[tuple[int, float | None, dict[str, Any]]] = []

    for idx, row in enumerate(rows):
        ts = _parse_ts(row.get("logged_at"))
        if is_main_set(row):
            pos = len(mains)
            mains.append((idx, ts, row))
            mains_by_key.setdefault(_owner_key(row), []).append(pos)
            drops_by_main_pos.append([])
        else:
            pending_drops.append((idx, ts, row))

    for d_idx, d_ts, d_row in pending_drops:
        candidates = mains_by_key.get(_owner_key(d_row))
        if not candidates:
            continue

        chosen_pos: int | None = None
        if len(candidates) == 1:
            chosen_pos = candidates[0]
        elif d_ts is not None:
            timed_before = [
                (mains[p][1], mains[p][0], p)
                for p in candidates
                if mains[p][1] is not None and mains[p][1] <= d_ts
            ]
            if timed_before:
                chosen_pos = max(timed_before)[2]
            else:
                earlier = [p for p in candidates if mains[p][0] < d_idx]
                chosen_pos = earlier[-1] if earlier else candidates[0]
        else:
            earlier = [p for p in candidates if mains[p][0] < d_idx]
            chosen_pos = earlier[-1] if earlier else candidates[0]

        drops_by_main_pos[chosen_pos].append((d_idx, d_ts, d_row))

    result: list[tuple[dict[str, Any], list[dict[str, Any]]]] = []
    for pos, (_, _, main_row) in enumerate(mains):
        drops_meta = sorted(
            drops_by_main_pos[pos],
            key=lambda item: (
                drop_index_of(item[2]),
                item[1] is None,
                item[1] or 0.0,
                item[0],
            ),
        )
        result.append((main_row, [item[2] for item in drops_meta]))
    return result
