import pytest

from backend.services.query import MAX_QUERY_ROWS, fetch_all_rows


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
