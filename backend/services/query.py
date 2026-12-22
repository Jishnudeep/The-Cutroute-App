from collections.abc import Callable, Iterable
from typing import Any

# PostgREST returns at most 1000 rows per select query by default.
MAX_QUERY_ROWS = 1000
# Chunk .in_() filters to keep PostgREST request URLs short.
IN_FILTER_BATCH_SIZE = 100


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


async def fetch_all_rows_by_ids(
    ids: Iterable[str],
    build_query: Callable[[list[str]], Any],
    *,
    batch_size: int = IN_FILTER_BATCH_SIZE,
) -> list[dict[str, Any]]:
    """Split an id list into blocks of batch_size and page through each block."""
    unique_ids = list(dict.fromkeys(str(i) for i in ids if i))
    if not unique_ids:
        return []

    rows: list[dict[str, Any]] = []
    for start in range(0, len(unique_ids), batch_size):
        chunk = unique_ids[start : start + batch_size]
        rows.extend(await fetch_all_rows(lambda c=chunk: build_query(c)))
    return rows
