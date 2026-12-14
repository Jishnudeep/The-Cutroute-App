import copy
from datetime import datetime, timezone
from typing import Any
import uuid
from postgrest.exceptions import APIError


class FakeUniqueViolation(APIError):
    """Raised when an insert or upsert violates a unique constraint."""

    def __init__(self, message: str = "Unique constraint violation"):
        super().__init__({"message": message, "code": "23505", "hint": None, "details": None})


class FakeResponse:
    def __init__(self, data: list[dict]):
        self.data = data


class FakeQuery:
    def __init__(self, fake_db: "FakeSupabase", table_name: str):
        self.fake_db = fake_db
        self.table_name = table_name
        self._table_data = fake_db.tables.setdefault(table_name, [])

        self._operation: str = "select"
        self._select_cols: str = "*"
        self._update_values: dict | None = None
        self._filters: list[tuple[str, str, Any]] = []
        self._orders: list[tuple[str, bool]] = []
        self._limit_n: int | None = None
        self._result_data: list[dict] | None = None

    def select(self, cols: str = "*") -> "FakeQuery":
        self._operation = "select"
        self._select_cols = cols
        return self

    def insert(self, row_or_list: dict | list[dict]) -> "FakeQuery":
        self._operation = "insert"
        rows = [row_or_list] if isinstance(row_or_list, dict) else list(row_or_list)
        inserted: list[dict] = []
        now_iso = datetime.now(timezone.utc).isoformat()

        # Check unique constraints before mutating
        for r in rows:
            new_row = copy.deepcopy(r)
            if "id" not in new_row or not new_row["id"]:
                new_row["id"] = str(uuid.uuid4())
            if "created_at" not in new_row:
                new_row["created_at"] = now_iso
            if "updated_at" not in new_row:
                new_row["updated_at"] = now_iso

            # Check unique constraints
            self.fake_db._check_unique_violation(self.table_name, new_row)
            self._table_data.append(new_row)
            inserted.append(new_row)

        self._result_data = inserted
        return self

    def upsert(self, row_or_list: dict | list[dict], on_conflict: str | None = None) -> "FakeQuery":
        self._operation = "upsert"
        rows = [row_or_list] if isinstance(row_or_list, dict) else list(row_or_list)
        conflict_cols = [c.strip() for c in on_conflict.split(",")] if on_conflict else ["id"]
        now_iso = datetime.now(timezone.utc).isoformat()
        upserted: list[dict] = []

        for r in rows:
            new_row = copy.deepcopy(r)
            matching_idx = None
            for idx, existing in enumerate(self._table_data):
                if all(str(existing.get(col)) == str(new_row.get(col)) for col in conflict_cols):
                    matching_idx = idx
                    break

            if matching_idx is not None:
                existing = self._table_data[matching_idx]
                existing.update(new_row)
                existing["updated_at"] = now_iso
                upserted.append(existing)
            else:
                if "id" not in new_row or not new_row["id"]:
                    new_row["id"] = str(uuid.uuid4())
                if "created_at" not in new_row:
                    new_row["created_at"] = now_iso
                if "updated_at" not in new_row:
                    new_row["updated_at"] = now_iso
                self.fake_db._check_unique_violation(self.table_name, new_row)
                self._table_data.append(new_row)
                upserted.append(new_row)

        self._result_data = upserted
        return self

    def update(self, values: dict) -> "FakeQuery":
        self._operation = "update"
        self._update_values = copy.deepcopy(values)
        return self

    def delete(self) -> "FakeQuery":
        self._operation = "delete"
        return self

    def eq(self, col: str, val: Any) -> "FakeQuery":
        self._filters.append(("eq", col, val))
        return self

    def gte(self, col: str, val: Any) -> "FakeQuery":
        self._filters.append(("gte", col, val))
        return self

    def lte(self, col: str, val: Any) -> "FakeQuery":
        self._filters.append(("lte", col, val))
        return self

    def in_(self, col: str, vals: list | tuple | set) -> "FakeQuery":
        self._filters.append(("in", col, list(vals)))
        return self

    def order(self, col: str, desc: bool = False) -> "FakeQuery":
        self._orders.append((col, desc))
        return self

    def limit(self, n: int) -> "FakeQuery":
        self._limit_n = n
        return self

    def _matches_filters(self, row: dict) -> bool:
        for op, col, val in self._filters:
            row_val = row.get(col)
            if op == "eq":
                if row_val != val and str(row_val) != str(val):
                    return False
            elif op == "gte":
                if row_val is None or row_val < val:
                    return False
            elif op == "lte":
                if row_val is None or row_val > val:
                    return False
            elif op == "in":
                if row_val not in val and str(row_val) not in [str(v) for v in val]:
                    return False
        return True

    async def execute(self) -> FakeResponse:
        now_iso = datetime.now(timezone.utc).isoformat()

        if self._operation in ("insert", "upsert"):
            return FakeResponse(data=copy.deepcopy(self._result_data or []))

        matching_rows = [row for row in self._table_data if self._matches_filters(row)]

        if self._operation == "delete":
            deleted = []
            for row in matching_rows:
                self._table_data.remove(row)
                deleted.append(copy.deepcopy(row))
            return FakeResponse(data=deleted)

        if self._operation == "update":
            updated = []
            for row in matching_rows:
                if self._update_values:
                    row.update(self._update_values)
                row["updated_at"] = now_iso
                updated.append(copy.deepcopy(row))
            return FakeResponse(data=updated)

        # Select operation
        res = list(matching_rows)
        for col, desc in reversed(self._orders):
            res.sort(
                key=lambda r, c=col: (r.get(c) is None, r.get(c)),
                reverse=desc,
            )
        if self._limit_n is not None:
            res = res[: self._limit_n]

        if self._select_cols != "*":
            cols = [c.strip() for c in self._select_cols.split(",")]
            res = [{col: r.get(col) for col in cols} for r in res]

        return FakeResponse(data=copy.deepcopy(res))


class FakeSupabase:
    def __init__(
        self,
        tables: dict[str, list[dict]] | None = None,
        unique_constraints: dict[str, list[tuple[str, ...]]] | None = None,
    ):
        self.tables: dict[str, list[dict]] = (
            {k: [copy.deepcopy(r) for r in v] for k, v in tables.items()}
            if tables is not None
            else {}
        )
        self.unique_constraints: dict[str, list[tuple[str, ...]]] = unique_constraints or {}

    def table(self, name: str) -> FakeQuery:
        return FakeQuery(self, name)

    def add_unique_constraint(self, table_name: str, cols: tuple[str, ...]) -> None:
        self.unique_constraints.setdefault(table_name, []).append(cols)

    def _check_unique_violation(self, table_name: str, new_row: dict) -> None:
        existing_rows = self.tables.get(table_name, [])
        # Check primary key id uniqueness if id is present
        if "id" in new_row:
            for row in existing_rows:
                if str(row.get("id")) == str(new_row.get("id")):
                    raise FakeUniqueViolation(f"Duplicate id in table {table_name}: {new_row.get('id')}")

        # Check explicit unique constraints for this table
        constraints = self.unique_constraints.get(table_name, [])
        for cols in constraints:
            if all(col in new_row for col in cols):
                for row in existing_rows:
                    if all(str(row.get(col)) == str(new_row.get(col)) for col in cols):
                        raise FakeUniqueViolation(
                            f"Unique constraint violation on {table_name} for columns {cols}"
                        )
