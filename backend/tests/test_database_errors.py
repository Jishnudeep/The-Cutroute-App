import json

import pytest
from postgrest.exceptions import APIError

from backend.main import postgrest_error_handler


def _error(code: str, message: str = "db message that must not leak") -> APIError:
    return APIError({"message": message, "code": code, "hint": None, "details": None})


@pytest.mark.parametrize(
    "code, status",
    [
        ("22P02", 422),  # invalid input syntax, for example a malformed UUID
        ("23505", 409),  # unique violation
        ("23503", 422),  # foreign key violation
        ("23514", 422),  # check constraint violation
        ("23502", 422),  # not-null violation
        ("XX000", 500),  # anything else stays a server error
    ],
)
async def test_database_error_maps_to_http_status(code, status):
    response = await postgrest_error_handler(None, _error(code))

    assert response.status_code == status
    body = json.loads(response.body)
    assert "db message that must not leak" not in body["detail"]
