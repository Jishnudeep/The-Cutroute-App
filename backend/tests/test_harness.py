import re
from pathlib import Path
import pytest
from postgrest.exceptions import APIError
from backend.tests.fakes import FakeUniqueViolation


def _parse_columns_from_migrations() -> dict[str, set[str]]:
    migrations_dir = Path(__file__).resolve().parent.parent / "migrations"
    tables: dict[str, set[str]] = {}

    for sql_file in sorted(migrations_dir.glob("*.sql")):
        sql = sql_file.read_text(encoding="utf-8")
        # Strip -- line comments
        sql = re.sub(r"--[^\n]*", "", sql)

        # DROP TABLE [IF EXISTS] <name> [CASCADE];
        for m in re.finditer(r"DROP\s+TABLE\s+(?:IF\s+EXISTS\s+)?(\w+)", sql, re.IGNORECASE):
            tables.pop(m.group(1), None)

        # CREATE TABLE [IF NOT EXISTS] <name> ( ... );
        for m in re.finditer(
            r"CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?(\w+)\s*\(",
            sql,
            re.IGNORECASE,
        ):
            table_name = m.group(1)
            start = m.end()
            depth = 1
            pos = start
            while pos < len(sql) and depth > 0:
                if sql[pos] == "(":
                    depth += 1
                elif sql[pos] == ")":
                    depth -= 1
                pos += 1
            body = sql[start : pos - 1]

            cols: set[str] = set()
            # Split top-level comma-separated items inside CREATE TABLE (...)
            items: list[str] = []
            buf: list[str] = []
            inner_depth = 0
            for ch in body:
                if ch == "(":
                    inner_depth += 1
                elif ch == ")":
                    inner_depth -= 1
                if ch == "," and inner_depth == 0:
                    items.append("".join(buf))
                    buf = []
                else:
                    buf.append(ch)
            if buf:
                items.append("".join(buf))

            for item in items:
                stripped = item.strip()
                if not stripped:
                    continue
                first_word = re.split(r"[\s(]+", stripped)[0].upper()
                if first_word in ("PRIMARY", "UNIQUE", "CHECK", "FOREIGN", "CONSTRAINT"):
                    continue
                cols.add(re.split(r"[\s(]+", stripped)[0])
            tables[table_name] = cols

        # ALTER TABLE <name> ... (ADD COLUMN ... | RENAME COLUMN ...)
        for m in re.finditer(r"ALTER\s+TABLE\s+(\w+)\s+(.*?);", sql, re.IGNORECASE | re.DOTALL):
            table_name = m.group(1)
            stmt = m.group(2)
            for add_m in re.finditer(
                r"ADD\s+COLUMN\s+(?:IF\s+NOT\s+EXISTS\s+)?(\w+)",
                stmt,
                re.IGNORECASE,
            ):
                tables.setdefault(table_name, set()).add(add_m.group(1))
            for ren_m in re.finditer(
                r"RENAME\s+COLUMN\s+(\w+)\s+TO\s+(\w+)",
                stmt,
                re.IGNORECASE,
            ):
                col_set = tables.setdefault(table_name, set())
                col_set.discard(ren_m.group(1))
                col_set.add(ren_m.group(2))

    return tables


def test_fake_supabase_columns_match_migrations():
    from backend.tests.fakes import CUTROUTE_TABLE_COLUMNS

    migrated = _parse_columns_from_migrations()
    assert set(CUTROUTE_TABLE_COLUMNS.keys()) == set(migrated.keys())
    for table, cols in migrated.items():
        assert set(CUTROUTE_TABLE_COLUMNS[table]) == cols, f"Column mismatch on {table}"


@pytest.mark.asyncio
async def test_fake_supabase_rejects_unknown_column_with_pgrst204(fake_db):
    # insert
    with pytest.raises(APIError) as ins_exc:
        fake_db.table("profiles").insert({"id": "u1", "email": "u1@example.com", "floor_applied": False})
    assert ins_exc.value.code == "PGRST204"

    # upsert
    with pytest.raises(APIError) as ups_exc:
        fake_db.table("profiles").upsert({"id": "u1", "email": "u1@example.com", "bogus_col": 1}, on_conflict="id")
    assert ups_exc.value.code == "PGRST204"

    # update (even when no rows match)
    with pytest.raises(APIError) as upd_exc:
        await fake_db.table("profiles").update({"floor_applied": True}).eq("id", "u1").execute()
    assert upd_exc.value.code == "PGRST204"


@pytest.mark.asyncio
async def test_fake_insert_select_filters_by_user(client, fake_db):
    fake_db.table("meals").insert([
        {
            "name": "Oatmeal",
            "calories": 350,
            "date": "2026-01-01",
            "user_id": "user-a",
        },
        {
            "name": "Chicken Rice",
            "calories": 600,
            "date": "2026-01-01",
            "user_id": "user-a",
        },
        {
            "name": "Salad",
            "calories": 200,
            "date": "2026-01-01",
            "user_id": "user-b",
        },
    ])

    response = await client.get("/api/meals?date=2026-01-01")
    assert response.status_code == 200
    data = response.json()
    assert len(data) == 2
    assert all(item["user_id"] == "user-a" for item in data)
    assert {item["name"] for item in data} == {"Oatmeal", "Chicken Rice"}


@pytest.mark.asyncio
async def test_fake_upsert_on_conflict_replaces_row(fake_db):
    fake_db.table("weights").insert({
        "id": "w1",
        "user_id": "user-a",
        "date": "2026-01-01",
        "weight_kg": 80.0,
    })

    # Upsert with matching on_conflict="user_id,date" should update
    res = await fake_db.table("weights").upsert(
        {"user_id": "user-a", "date": "2026-01-01", "weight_kg": 81.5},
        on_conflict="user_id,date",
    ).execute()
    assert len(res.data) == 1
    assert res.data[0]["weight_kg"] == 81.5

    # Table should still have exactly 1 row
    check = await fake_db.table("weights").select("*").execute()
    assert len(check.data) == 1
    assert check.data[0]["weight_kg"] == 81.5

    # Upsert with different conflict key should insert a new row
    res2 = await fake_db.table("weights").upsert(
        {"user_id": "user-a", "date": "2026-01-02", "weight_kg": 81.0},
        on_conflict="user_id,date",
    ).execute()
    assert len(res2.data) == 1
    check2 = await fake_db.table("weights").select("*").execute()
    assert len(check2.data) == 2


@pytest.mark.asyncio
async def test_fake_unique_violation_raises(fake_db):
    fake_db.add_unique_constraint("weights", ("user_id", "date"))
    fake_db.table("weights").insert({
        "id": "w1",
        "user_id": "user-a",
        "date": "2026-01-01",
        "weight_kg": 80.0,
    })

    # Duplicate id raises FakeUniqueViolation
    with pytest.raises(FakeUniqueViolation):
        fake_db.table("weights").insert({
            "id": "w1",
            "user_id": "user-b",
            "date": "2026-01-02",
            "weight_kg": 85.0,
        })

    # Duplicate (user_id, date) constraint raises FakeUniqueViolation
    with pytest.raises(FakeUniqueViolation):
        fake_db.table("weights").insert({
            "id": "w2",
            "user_id": "user-a",
            "date": "2026-01-01",
            "weight_kg": 82.0,
        })


def test_fake_unique_violation_is_postgrest_api_error():
    from postgrest.exceptions import APIError

    err = FakeUniqueViolation("duplicate")
    assert isinstance(err, APIError)
    assert err.code == "23505"


@pytest.mark.asyncio
async def test_fake_multiple_orders_honored_in_order(fake_db):
    fake_db.table("items").insert([
        {"id": "1", "day": "2026-01-01", "created_at": "2026-01-01T10:00:00+00:00"},
        {"id": "2", "day": "2026-01-02", "created_at": "2026-01-01T08:00:00+00:00"},
        {"id": "3", "day": "2026-01-02", "created_at": "2026-01-01T12:00:00+00:00"},
        {"id": "4", "day": "2026-01-01", "created_at": "2026-01-05T14:00:00+00:00"},
    ])
    res = await (
        fake_db.table("items")
        .select("*")
        .order("day", desc=True)
        .order("created_at", desc=True)
        .execute()
    )
    assert [r["id"] for r in res.data] == ["3", "2", "4", "1"]
