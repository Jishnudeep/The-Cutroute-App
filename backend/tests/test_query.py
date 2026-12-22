import pytest

from backend.services.query import MAX_QUERY_ROWS, fetch_all_rows, fetch_all_rows_by_ids


@pytest.mark.asyncio
async def test_fetch_all_rows_pages_over_1000(fake_db):
    for i in range(1050):
        fake_db.table("body_weight_log").insert({
            "id": f"w-{i:04d}",
            "user_id": "user-a",
            "date": f"2026-{i:04d}",
            "weight_kg": 80.0,
        })

    rows = await fetch_all_rows(
        lambda: fake_db.table("body_weight_log").select("*").eq("user_id", "user-a").order("id")
    )
    assert len(rows) == 1050
    assert MAX_QUERY_ROWS == 1000


@pytest.mark.asyncio
async def test_fetch_all_rows_by_ids_chunks_in_100s_and_pages_each_chunk(fake_db):
    seen_chunk_sizes: list[int] = []

    class WrappingClient:
        def __init__(self, inner):
            self._inner = inner

        def table(self, name):
            q = self._inner.table(name)
            orig_in = q.in_

            def wrapped_in(col, vals):
                seen_chunk_sizes.append(len(vals))
                return orig_in(col, vals)

            q.in_ = wrapped_in
            return q

    ids = [f"s-{i:03d}" for i in range(250)]
    for sid in ids:
        fake_db.table("workout_sessions").insert({
            "id": sid,
            "user_id": "user-a",
            "start_time": "2026-12-20T10:00:00Z",
            "status": "completed",
            "local_date": "2026-12-20",
        })

    wrapped = WrappingClient(fake_db)
    rows = await fetch_all_rows_by_ids(
        ids,
        lambda chunk: wrapped.table("workout_sessions").select("*").eq("user_id", "user-a").in_("id", chunk).order("id"),
    )
    assert len(rows) == 250
    # 250 ids split into chunks of 100, 100, 50
    assert seen_chunk_sizes == [100, 100, 50]
