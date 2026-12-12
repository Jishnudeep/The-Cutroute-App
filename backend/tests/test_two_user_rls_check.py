import io
from datetime import datetime, timedelta, timezone
from fastapi.testclient import TestClient
import httpx
from jose import jwt
import pytest

from backend.config import settings
from backend.dependencies import get_supabase_client
from backend.main import app
from backend.schemas.auth import TokenResponse
from backend.services import auth_service
from backend.tests.fakes import FakeSupabase
from backend.scripts.two_user_rls_check import run_rls_check


def _mint_hs256_token(user_id: str, email: str) -> str:
    secret = settings.SUPABASE_JWT_SECRET
    assert secret is not None
    return jwt.encode(
        {
            "sub": user_id,
            "aud": "authenticated",
            "role": "authenticated",
            "email": email,
            "exp": datetime.now(timezone.utc) + timedelta(hours=1),
        },
        secret,
        algorithm="HS256",
    )


@pytest.fixture
def rls_env(monkeypatch):
    fake_db = FakeSupabase()
    user_counter = {"count": 0}
    issued_tokens: dict[str, str] = {}
    signout_calls: list[str] = []

    async def fake_sign_up(user):
        user_counter["count"] += 1
        uid = f"rls-user-{user_counter['count']}"
        token = _mint_hs256_token(uid, user.email)
        issued_tokens[uid] = token
        return TokenResponse(
            access_token=token,
            refresh_token=f"refresh-secret-{uid}",
        )

    async def fake_sign_out(client):
        signout_calls.append("signout")

    monkeypatch.setattr(auth_service, "sign_up", fake_sign_up)
    monkeypatch.setattr(auth_service, "sign_out", fake_sign_out)

    app.dependency_overrides[get_supabase_client] = lambda: fake_db
    try:
        with TestClient(app) as client:
            yield {
                "client": client,
                "fake_db": fake_db,
                "issued_tokens": issued_tokens,
                "signout_calls": signout_calls,
            }
    finally:
        app.dependency_overrides.clear()


def test_rls_check_all_blocked_passes(rls_env):
    buf = io.StringIO()
    result = run_rls_check(rls_env["client"], out=buf)

    output = buf.getvalue()
    assert result.passed is True
    assert result.cleanup_ok is True
    assert result.failures == []
    assert result.cleanup_errors == []
    assert result.exit_code == 0
    assert result.checks_run >= 15

    # Cleanup removed A's routine and custom exercise and signed out both users
    assert rls_env["fake_db"].tables.get("routines", []) == []
    remaining_custom = [
        ex
        for ex in rls_env["fake_db"].tables.get("exercises", [])
        if ex.get("name", "").startswith("RLS Check Press")
    ]
    assert remaining_custom == []
    assert len(rls_env["signout_calls"]) == 2

    # Missing endpoints are explicitly noted rather than invented
    assert "GET /api/workouts/{id}" in output
    assert "DELETE /api/workouts/{id}/feedback" in output

    # Secrets and tokens are never printed
    for token in rls_env["issued_tokens"].values():
        assert token not in output
    assert "refresh-secret" not in output


@pytest.mark.parametrize(
    ("leak_method", "leak_path_suffix", "expected_attempt_hint"),
    [
        ("GET", "/api/routines/", "GET /api/routines/{id}"),
        ("GET", "/api/routines", "GET /api/routines"),
        ("GET", "/api/workouts/active", "GET /api/workouts/active"),
        ("GET", "/api/workouts/calendar", "GET /api/workouts/calendar"),
        ("GET", "/api/workouts/recovery", "GET /api/workouts/recovery"),
        ("POST", "/feedback", "POST /api/workouts/{id}/feedback"),
    ],
)
def test_rls_check_detects_leak_and_never_prints_secrets(
    rls_env, leak_method, leak_path_suffix, expected_attempt_hint
):
    inner_client: TestClient = rls_env["client"]
    issued_tokens: dict[str, str] = rls_env["issued_tokens"]
    secret_marker = "TOP_SECRET_A_PAYLOAD_MARKER"

    class LeakyClient:
        def __init__(self, wrapped):
            self._wrapped = wrapped

        def request(self, method: str, url: str, **kwargs):
            headers = kwargs.get("headers") or {}
            auth = headers.get("Authorization", "")
            token_b = issued_tokens.get("rls-user-2")
            is_user_b = token_b is not None and auth == f"Bearer {token_b}"

            if is_user_b and method.upper() == leak_method:
                if leak_path_suffix == "/api/routines/" and url.startswith("/api/routines/"):
                    return httpx.Response(
                        200,
                        json={"id": url.split("/")[-1], "name": secret_marker, "exercises": []},
                    )
                if leak_path_suffix == "/api/routines" and url == "/api/routines":
                    return httpx.Response(
                        200,
                        json=[{"id": "leaked-r", "name": secret_marker, "exercises": []}],
                    )
                if leak_path_suffix == "/api/workouts/active" and url == "/api/workouts/active":
                    return httpx.Response(
                        200,
                        json={"id": "leaked-s", "status": "in_progress", "sets": [{"id": secret_marker}]},
                    )
                if leak_path_suffix == "/api/workouts/calendar" and url.startswith("/api/workouts/calendar"):
                    return httpx.Response(
                        200,
                        json={"dates": ["2026-12-12"]},
                    )
                if leak_path_suffix == "/api/workouts/recovery" and url == "/api/workouts/recovery":
                    return httpx.Response(
                        200,
                        json=[
                            {
                                "muscle_group": "chest",
                                "recovery_pct": 55.0,
                                "last_session_id": secret_marker,
                                "last_rpe": 8,
                            }
                        ],
                    )
                if leak_path_suffix == "/feedback" and url.endswith("/feedback"):
                    return httpx.Response(
                        201,
                        json={
                            "id": "fb-leak",
                            "session_id": secret_marker,
                            "rpe": 8,
                            "rpe_descriptor": "Hard",
                            "affected_muscle_groups": ["chest"],
                        },
                    )

            return self._wrapped.request(method, url, **kwargs)

        def get(self, url: str, **kwargs):
            return self.request("GET", url, **kwargs)

        def post(self, url: str, **kwargs):
            return self.request("POST", url, **kwargs)

        def put(self, url: str, **kwargs):
            return self.request("PUT", url, **kwargs)

        def delete(self, url: str, **kwargs):
            return self.request("DELETE", url, **kwargs)

    buf = io.StringIO()
    result = run_rls_check(LeakyClient(inner_client), out=buf)
    output = buf.getvalue()

    assert result.passed is False
    assert result.exit_code == 1
    assert any(expected_attempt_hint in f for f in result.failures), result.failures
    assert result.cleanup_ok is True

    # Must never print A's leaked data, private note, or tokens
    assert secret_marker not in output
    assert all(secret_marker not in f for f in result.failures)
    for token in issued_tokens.values():
        assert token not in output


def test_rls_check_runs_cleanup_when_check_raises(rls_env):
    inner_client: TestClient = rls_env["client"]
    issued_tokens: dict[str, str] = rls_env["issued_tokens"]
    deleted_paths: list[str] = []

    class ExplodingClient:
        def __init__(self, wrapped):
            self._wrapped = wrapped

        def request(self, method: str, url: str, **kwargs):
            headers = kwargs.get("headers") or {}
            auth = headers.get("Authorization", "")
            token_b = issued_tokens.get("rls-user-2")
            is_user_b = token_b is not None and auth == f"Bearer {token_b}"

            if is_user_b and method.upper() == "GET" and url == "/api/workouts/active":
                raise RuntimeError("Simulated transport boom")

            if method.upper() == "DELETE" and not is_user_b:
                deleted_paths.append(url)

            return self._wrapped.request(method, url, **kwargs)

        def get(self, url: str, **kwargs):
            return self.request("GET", url, **kwargs)

        def post(self, url: str, **kwargs):
            return self.request("POST", url, **kwargs)

        def put(self, url: str, **kwargs):
            return self.request("PUT", url, **kwargs)

        def delete(self, url: str, **kwargs):
            return self.request("DELETE", url, **kwargs)

    buf = io.StringIO()
    result = run_rls_check(ExplodingClient(inner_client), out=buf)

    assert result.passed is False
    assert result.exit_code == 1
    assert result.cleanup_ok is True
    assert any(p.startswith("/api/workouts/") for p in deleted_paths)
    assert any(p.startswith("/api/routines/") for p in deleted_paths)
    assert any(p.startswith("/api/exercises/") for p in deleted_paths)
    assert len(rls_env["signout_calls"]) == 2


def test_rls_check_fails_when_cleanup_fails(rls_env):
    inner_client: TestClient = rls_env["client"]
    issued_tokens: dict[str, str] = rls_env["issued_tokens"]

    class FailingCleanupClient:
        def __init__(self, wrapped):
            self._wrapped = wrapped

        def request(self, method: str, url: str, **kwargs):
            headers = kwargs.get("headers") or {}
            auth = headers.get("Authorization", "")
            token_a = issued_tokens.get("rls-user-1")
            if method.upper() == "DELETE" and auth == f"Bearer {token_a}" and url.startswith("/api/routines/"):
                return httpx.Response(500, json={"detail": "cleanup error"})
            return self._wrapped.request(method, url, **kwargs)

        def get(self, url: str, **kwargs):
            return self.request("GET", url, **kwargs)

        def post(self, url: str, **kwargs):
            return self.request("POST", url, **kwargs)

        def put(self, url: str, **kwargs):
            return self.request("PUT", url, **kwargs)

        def delete(self, url: str, **kwargs):
            return self.request("DELETE", url, **kwargs)

    buf = io.StringIO()
    result = run_rls_check(FailingCleanupClient(inner_client), out=buf)

    assert result.passed is True
    assert result.cleanup_ok is False
    assert result.cleanup_errors
    assert result.exit_code == 1
