import os
import pytest
from httpx import AsyncClient, ASGITransport

# Give the three SUPABASE_* fields test defaults through the .env-less test environment
os.environ.setdefault("SUPABASE_URL", "https://fake.supabase.co")
os.environ.setdefault("SUPABASE_KEY", "fake-anon-key")
os.environ.setdefault("SUPABASE_JWT_SECRET", "fake-jwt-secret-at-least-32-characters-long")

import backend.config
if backend.config.settings is None:
    backend.config.settings = backend.config.Settings()

from backend.main import app
from backend.dependencies import get_current_user, get_supabase_client
from backend.tests.fakes import FakeSupabase


@pytest.fixture
def fake_db() -> FakeSupabase:
    return FakeSupabase()


@pytest.fixture
def current_user_state():
    return {"user_id": "user-a"}


@pytest.fixture
def as_user(current_user_state):
    def _switch(user_id: str):
        current_user_state["user_id"] = user_id
    return _switch


@pytest.fixture
async def client(fake_db, current_user_state):
    app.dependency_overrides[get_supabase_client] = lambda: fake_db
    app.dependency_overrides[get_current_user] = lambda: {"user_id": current_user_state["user_id"]}

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        yield ac

    app.dependency_overrides.clear()
