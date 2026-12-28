from collections.abc import Sequence

from fastapi import HTTPException, status

from backend.schemas.routines import RoutineExerciseIn

INVALID_SUPERSET_DETAIL = (
    "A superset needs two or more exercises next to each other in the routine."
)


def validate_superset_groups(exercises: Sequence[RoutineExerciseIn]) -> None:
    """Validate superset_group placement across a routine's exercises.

    When any exercise carries a superset_group:
    - no two exercises may share a sort_order
    - ordered by sort_order, every group number must appear as one contiguous
      run of two or more neighbouring exercises.
    """
    if not any(ex.superset_group is not None for ex in exercises):
        return

    sort_orders = [ex.sort_order for ex in exercises]
    if len(set(sort_orders)) != len(sort_orders):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=INVALID_SUPERSET_DETAIL,
        )

    ordered = sorted(exercises, key=lambda ex: ex.sort_order)
    seen_groups: set[int] = set()
    i = 0
    while i < len(ordered):
        group = ordered[i].superset_group
        if group is None:
            i += 1
            continue
        if group in seen_groups:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=INVALID_SUPERSET_DETAIL,
            )
        run_end = i
        while run_end < len(ordered) and ordered[run_end].superset_group == group:
            run_end += 1
        if run_end - i < 2:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=INVALID_SUPERSET_DETAIL,
            )
        seen_groups.add(group)
        i = run_end
