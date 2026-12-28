import copy
from datetime import datetime, timezone
from typing import Any
import uuid
from postgrest.exceptions import APIError


CUTROUTE_TABLE_COLUMNS: dict[str, frozenset[str]] = {
    "profiles": frozenset({
        "id",
        "email",
        "name",
        "avatar_url",
        "gender",
        "age",
        "height_cm",
        "weight_kg",
        "goal_type",
        "target_weight_kg",
        "goal",
        "activity_level",
        "maintenance_calories",
        "daily_calorie_target",
        "daily_protein_target_g",
        "daily_carbs_target_g",
        "daily_fat_target_g",
        "step_goal",
        "cardio_adds_to_budget",
        "onboarding_completed",
        "created_at",
        "updated_at",
        "timezone",
        "weekly_rate_kg",
    }),
    "body_weight_log": frozenset({
        "id",
        "user_id",
        "weight_kg",
        "date",
        "created_at",
        "updated_at",
    }),
    "routines": frozenset({
        "id",
        "user_id",
        "name",
        "notes",
        "is_archived",
        "created_at",
        "updated_at",
    }),
    "exercises": frozenset({
        "id",
        "user_id",
        "name",
        "name_key",
        "muscle_group",
        "equipment",
        "is_archived",
        "created_at",
        "updated_at",
    }),
    "routine_exercises": frozenset({
        "id",
        "user_id",
        "routine_id",
        "exercise_id",
        "sort_order",
        "target_sets",
        "target_reps_min",
        "target_reps_max",
        "start_weight_kg",
        "superset_group",
        "created_at",
        "updated_at",
    }),
    "workout_sessions": frozenset({
        "id",
        "user_id",
        "routine_id",
        "start_time",
        "end_time",
        "status",
        "created_at",
        "updated_at",
        "local_date",
        "client_id",
    }),
    "workout_sets_logged": frozenset({
        "id",
        "user_id",
        "session_id",
        "exercise_id",
        "set_number",
        "drop_index",
        "superset_group",
        "reps",
        "weight_kg",
        "completed",
        "created_at",
        "updated_at",
        "exercise_name",
        "rest_seconds",
        "client_id",
        "logged_at",
    }),
    "workout_feedback": frozenset({
        "id",
        "session_id",
        "user_id",
        "rpe",
        "rpe_descriptor",
        "private_note",
        "affected_muscle_groups",
        "created_at",
        "updated_at",
    }),
    "muscle_recovery_state": frozenset({
        "id",
        "user_id",
        "muscle_group",
        "last_session_id",
        "last_trained_at",
        "last_rpe",
        "full_recovery_at",
        "base_recovery_hours",
        "effective_recovery_hours",
        "created_at",
        "updated_at",
    }),
    "meals": frozenset({
        "id",
        "user_id",
        "name",
        "calories",
        "protein_g",
        "carbs_g",
        "fat_g",
        "fiber_g",
        "meal_type",
        "date",
        "created_at",
        "updated_at",
        "source",
        "logged_at",
    }),
    "cardio_sessions": frozenset({
        "id",
        "user_id",
        "type",
        "duration_minutes",
        "calories_burned",
        "distance_km",
        "date",
        "created_at",
        "updated_at",
        "activity_type",
        "intensity",
    }),
    "steps": frozenset({
        "id",
        "user_id",
        "step_count",
        "date",
        "created_at",
        "updated_at",
    }),
    "ai_reviews": frozenset({
        "id",
        "user_id",
        "review_type",
        "date",
        "review_text",
        "scores",
        "input_snapshot",
        "created_at",
        "updated_at",
    }),
}


MAX_FAKE_SELECT_ROWS = 1000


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
        self._range_bounds: tuple[int, int] | None = None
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

        # Validate columns and unique constraints before mutating
        for r in rows:
            self.fake_db._validate_columns(self.table_name, r)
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
            self.fake_db._validate_columns(self.table_name, r)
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

    def range(self, start: int, end: int) -> "FakeQuery":
        self._range_bounds = (start, end)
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
            if self._update_values:
                self.fake_db._validate_columns(self.table_name, self._update_values)
            updated = []
            for row in matching_rows:
                if self._update_values:
                    row.update(self._update_values)
                row["updated_at"] = now_iso
                updated.append(copy.deepcopy(row))
            return FakeResponse(data=updated)

        # Select operation
        self.fake_db.select_history.append((self.table_name, self._select_cols))
        res = list(matching_rows)
        for col, desc in reversed(self._orders):
            res.sort(
                key=lambda r, c=col: (r.get(c) is None, r.get(c)),
                reverse=desc,
            )
        if self._range_bounds is not None:
            start, end = self._range_bounds
            if end < start:
                res = []
            else:
                res = res[start : end + 1]
        effective_limit = (
            min(self._limit_n, MAX_FAKE_SELECT_ROWS)
            if self._limit_n is not None
            else MAX_FAKE_SELECT_ROWS
        )
        res = res[:effective_limit]

        if self._select_cols != "*":
            cols = [c.strip() for c in self._select_cols.split(",")]
            missing = self.fake_db.missing_columns.get(self.table_name, ())
            for col in cols:
                if col in missing:
                    raise APIError({
                        "message": f"column {self.table_name}.{col} does not exist",
                        "code": "42703",
                        "hint": None,
                        "details": None,
                    })
            res = [{col: r.get(col) for col in cols} for r in res]
        else:
            missing = self.fake_db.missing_columns.get(self.table_name, ())
            if missing:
                res = [{k: v for k, v in r.items() if k not in missing} for r in res]

        return FakeResponse(data=copy.deepcopy(res))


class FakeSupabase:
    def __init__(
        self,
        tables: dict[str, list[dict]] | None = None,
        unique_constraints: dict[str, list[tuple[str, ...]]] | None = None,
        missing_columns: dict[str, set[str] | frozenset[str]] | None = None,
    ):
        self.tables: dict[str, list[dict]] = (
            {k: [copy.deepcopy(r) for r in v] for k, v in tables.items()}
            if tables is not None
            else {}
        )
        self.unique_constraints: dict[str, list[tuple[str, ...]]] = unique_constraints or {}
        self.missing_columns: dict[str, set[str]] = (
            {k: set(v) for k, v in missing_columns.items()}
            if missing_columns is not None
            else {}
        )
        self.select_history: list[tuple[str, str]] = []

    def table(self, name: str) -> FakeQuery:
        return FakeQuery(self, name)

    def add_unique_constraint(self, table_name: str, cols: tuple[str, ...]) -> None:
        self.unique_constraints.setdefault(table_name, []).append(cols)

    def drop_column(self, table_name: str, column: str) -> None:
        self.missing_columns.setdefault(table_name, set()).add(column)

    def _validate_columns(self, table_name: str, row: dict[str, Any]) -> None:
        allowed = CUTROUTE_TABLE_COLUMNS.get(table_name)
        if allowed is None:
            return
        missing = self.missing_columns.get(table_name, ())
        for col in row:
            if col not in allowed or col in missing:
                raise APIError({
                    "message": f"Could not find the '{col}' column of '{table_name}' in the schema cache",
                    "code": "PGRST204",
                    "hint": None,
                    "details": None,
                })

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
            if all(new_row.get(col) is not None for col in cols):
                for row in existing_rows:
                    if all(str(row.get(col)) == str(new_row.get(col)) for col in cols):
                        raise FakeUniqueViolation(
                            f"Unique constraint violation on {table_name} for columns {cols}"
                        )
