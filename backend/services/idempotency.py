from typing import Any
from uuid import UUID
from fastapi import HTTPException, status
from postgrest.exceptions import APIError
from supabase import AsyncClient


async def idempotent_insert_by_id(
    supabase_client: AsyncClient,
    table: str,
    user_id: str,
    row_id: UUID | None,
    data: dict[str, Any],
    *,
    conflict_detail: str,
    failure_detail: str,
) -> tuple[dict[str, Any], int]:
    """Inserts a row idempotently when a client-supplied UUID primary key is provided."""
    if row_id is not None:
        id_str = str(row_id)
        existing = await (
            supabase_client.table(table)
            .select("*")
            .eq("id", id_str)
            .eq("user_id", user_id)
            .execute()
        )
        if existing.data:
            return existing.data[0], status.HTTP_200_OK
        data = {**data, "id": id_str}

    try:
        res = await supabase_client.table(table).insert(data).execute()
    except APIError as exc:
        if row_id is not None and exc.code == "23505":
            raced = await (
                supabase_client.table(table)
                .select("*")
                .eq("id", str(row_id))
                .eq("user_id", user_id)
                .execute()
            )
            if raced.data:
                return raced.data[0], status.HTTP_200_OK
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=conflict_detail,
            ) from exc
        raise

    if not res.data:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=failure_detail)
    return res.data[0], status.HTTP_201_CREATED
