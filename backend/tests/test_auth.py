from unittest.mock import AsyncMock, MagicMock
import pytest
from backend.dependencies import get_supabase_client
from backend.main import app


@pytest.mark.asyncio
async def test_two_signins_construct_two_different_clients(client, monkeypatch):
    clients_constructed = []

    from backend import database
    async def mock_new_anon():
        c = MagicMock()
        mock_auth_res = MagicMock()
        mock_session = MagicMock()
        mock_session.access_token = "mock-token"
        mock_session.refresh_token = "mock-refresh"
        mock_auth_res.session = mock_session
        c.auth.sign_in_with_password = AsyncMock(return_value=mock_auth_res)
        clients_constructed.append(c)
        return c

    monkeypatch.setattr(database, "new_anon_client", mock_new_anon)

    res1 = await client.post("/api/auth/signin", json={"email": "u1@example.com", "password": "p1"})
    assert res1.status_code == 200
    res2 = await client.post("/api/auth/signin", json={"email": "u2@example.com", "password": "p2"})
    assert res2.status_code == 200

    assert len(clients_constructed) == 2
    assert clients_constructed[0] is not clients_constructed[1]


@pytest.mark.asyncio
async def test_signup_with_session_returns_200(client, monkeypatch):
    mock_session = MagicMock()
    mock_session.access_token = "mock-access-token"
    mock_session.refresh_token = "mock-refresh-token"

    mock_auth_res = MagicMock()
    mock_auth_res.session = mock_session

    mock_anon_client = MagicMock()
    mock_anon_client.auth.sign_up = AsyncMock(return_value=mock_auth_res)

    from backend import database
    monkeypatch.setattr(database, "new_anon_client", AsyncMock(return_value=mock_anon_client))

    response = await client.post(
        "/api/auth/signup",
        json={"email": "test@example.com", "password": "password123"},
    )
    assert response.status_code == 200
    data = response.json()
    assert data["access_token"] == "mock-access-token"
    assert data["refresh_token"] == "mock-refresh-token"


@pytest.mark.asyncio
async def test_signup_without_session_returns_202(client, monkeypatch):
    mock_auth_res = MagicMock()
    mock_auth_res.session = None

    mock_anon_client = MagicMock()
    mock_anon_client.auth.sign_up = AsyncMock(return_value=mock_auth_res)

    from backend import database
    monkeypatch.setattr(database, "new_anon_client", AsyncMock(return_value=mock_anon_client))

    response = await client.post(
        "/api/auth/signup",
        json={"email": "unconfirmed@example.com", "password": "password123"},
    )
    assert response.status_code == 202
    data = response.json()
    assert data == {"status": "confirmation_required"}


@pytest.mark.asyncio
async def test_signout_calls_upstream_and_returns_204(client):
    mock_client = MagicMock()
    mock_client.auth.sign_out = AsyncMock()

    app.dependency_overrides[get_supabase_client] = lambda: mock_client

    response = await client.post("/api/auth/signout")
    assert response.status_code == 204
    mock_client.auth.sign_out.assert_awaited_once_with(scope="global")


@pytest.mark.asyncio
async def test_signout_upstream_failure_still_returns_204(client):
    mock_client = MagicMock()
    mock_client.auth.sign_out = AsyncMock(side_effect=Exception("Supabase network error"))

    app.dependency_overrides[get_supabase_client] = lambda: mock_client

    response = await client.post("/api/auth/signout")
    assert response.status_code == 204
