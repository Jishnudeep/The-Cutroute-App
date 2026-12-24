from collections.abc import Callable
from typing import Any

# PostgREST returns at most 1000 rows per select query by default.
MAX_QUERY_ROWS = 1000


async def fetch_all_rows(build_query: Callable[[], Any]) -> list[dict[str, Any]]:
    """Page through a PostgREST select query in MAX_QUERY_ROWS blocks using .range()."""
    rows: list[dict[str, Any]] = []
    offset = 0
    while True:
        res = await build_query().range(offset, offset + MAX_QUERY_ROWS - 1).execute()
        batch = res.data or []
        rows.extend(batch)
        if len(batch) < MAX_QUERY_ROWS:
            break
        offset += MAX_QUERY_ROWS
    return rows
