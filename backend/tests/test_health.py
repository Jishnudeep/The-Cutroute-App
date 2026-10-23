import pytest


@pytest.mark.asyncio
async def test_health_returns_ok_without_auth(client):
    res = await client.get("/health")
    assert res.status_code == 200
    assert res.json() == {"status": "ok"}
