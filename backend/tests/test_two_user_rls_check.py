import io
from datetime import datetime, timedelta, timezone
from urllib.parse import parse_qs, urlparse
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
import backend.scripts.two_user_rls_check as rls_mod
from backend.scripts.two_user_rls_check import run_rls_check


def _mint_test_token(user_id: str, email: str) -> str:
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


class FakePostgrestClient:
    """Minimal PostgREST simulator backed by FakeSupabase to test direct-table RLS."""

    def __init__(
        self,
        fake_db: FakeSupabase,
        token_to_uid: dict[str, str],
        expected_apikey: str,
        *,
        rls_disabled_targets: set[tuple[str, str]] | None = None,
    ):
        self.fake_db = fake_db
        self.token_to_uid = token_to_uid
        self.expected_apikey = expected_apikey
        self.rls_disabled_targets = rls_disabled_targets or set()
        self.requests: list[tuple[str, str]] = []

    def request(self, method: str, url: str, **kwargs) -> httpx.Response:
        method_upper = method.upper()
        self.requests.append((method_upper, url))
        headers = kwargs.get("headers") or {}
        if headers.get("apikey") != self.expected_apikey:
            return httpx.Response(401, json={"message": "Invalid API key"})

        auth = headers.get("Authorization", "")
        token = auth.removeprefix("Bearer ") if auth.startswith("Bearer ") else ""
        uid = self.token_to_uid.get(token)
        if not uid:
            return httpx.Response(401, json={"message": "Invalid JWT"})

        if method_upper in ("PATCH", "DELETE") and headers.get("Prefer") != "return=representation":
            return httpx.Response(400, json={"message": "Missing Prefer: return=representation"})

        parsed = urlparse(url)
        # Expect /rest/v1/<table>
        parts = [p for p in parsed.path.split("/") if p]
        if len(parts) != 3 or parts[0] != "rest" or parts[1] != "v1":
            return httpx.Response(404, json={"message": "Not found"})
        table = parts[2]

        qs = parse_qs(parsed.query)
        rows = self.fake_db.tables.setdefault(table, [])
        rls_enforced = (table, method_upper) not in self.rls_disabled_targets

        def matches(row: dict) -> bool:
            if rls_enforced and str(row.get("user_id")) != uid:
                return False
            for col, vals in qs.items():
                if col == "select":
                    continue
                for v in vals:
                    if v.startswith("eq."):
                        target = v[3:]
                        if str(row.get(col)) != target:
                            return False
            return True

        matched = [r for r in rows if matches(r)]

        if method_upper == "GET":
            return httpx.Response(200, json=[dict(r) for r in matched])

        if method_upper == "PATCH":
            body = kwargs.get("json") or {}
            updated = []
            for r in matched:
                r.update(body)
                updated.append(dict(r))
            return httpx.Response(200, json=updated)

        if method_upper == "DELETE":
            deleted = []
            for r in matched:
                rows.remove(r)
                deleted.append(dict(r))
            return httpx.Response(200, json=deleted)

        return httpx.Response(405, json={"message": "Method not allowed"})

    def get(self, url: str, **kwargs) -> httpx.Response:
        return self.request("GET", url, **kwargs)

    def patch(self, url: str, **kwargs) -> httpx.Response:
        return self.request("PATCH", url, **kwargs)

    def delete(self, url: str, **kwargs) -> httpx.Response:
        return self.request("DELETE", url, **kwargs)

    def close(self) -> None:
        pass


@pytest.fixture
def rls_env(monkeypatch):
    fake_db = FakeSupabase()
    user_counter = {"count": 0}
    issued_tokens: dict[str, str] = {}
    token_to_uid: dict[str, str] = {}
    signout_calls: list[str] = []

    async def fake_sign_up(user):
        user_counter["count"] += 1
        uid = f"rls-user-{user_counter['count']}"
        token = _mint_test_token(uid, user.email)
        issued_tokens[uid] = token
        token_to_uid[token] = uid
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
            pg_client = FakePostgrestClient(
                fake_db,
                token_to_uid,
                expected_apikey=settings.SUPABASE_KEY,
            )
            yield {
                "client": client,
                "pg_client": pg_client,
                "fake_db": fake_db,
                "issued_tokens": issued_tokens,
                "token_to_uid": token_to_uid,
                "signout_calls": signout_calls,
            }
    finally:
        app.dependency_overrides.clear()


def test_forged_token_helpers_and_args_removed():
    assert not hasattr(rls_mod, "generate_test_jwt")
    parser = rls_mod.build_parser()
    option_strings = {opt for action in parser._actions for opt in action.option_strings}
    assert "--jwt-secret" not in option_strings
    assert "--token-a" not in option_strings
    assert "--token-b" not in option_strings


def test_rls_check_all_blocked_passes(rls_env):
    buf = io.StringIO()
    result = run_rls_check(
        rls_env["client"],
        postgrest_client=rls_env["pg_client"],
        out=buf,
    )

    output = buf.getvalue()
    assert result.passed is True
    assert result.cleanup_ok is True
    assert result.failures == []
    assert result.cleanup_errors == []
    assert result.exit_code == 0
    assert result.checks_run >= 30
    assert len(result.throwaway_emails) == 2
    assert all(e.startswith("rls-check-") for e in result.throwaway_emails)

    # Cleanup removed A's routine and custom exercise and signed out both users
    assert rls_env["fake_db"].tables.get("routines", []) == []
    remaining_custom = [
        ex
        for ex in rls_env["fake_db"].tables.get("exercises", [])
        if ex.get("name", "").startswith("RLS Check Press")
    ]
    assert remaining_custom == []
    assert len(rls_env["signout_calls"]) == 2

    # PostgREST direct checks ran against all 5 tables
    pg_urls = [url for _, url in rls_env["pg_client"].requests]
    for table in (
        "routines",
        "routine_exercises",
        "workout_sessions",
        "workout_sets_logged",
        "workout_feedback",
    ):
        assert any(f"/rest/v1/{table}?" in u for u in pg_urls), f"Missing PostgREST check for {table}"

    # Owner decision: throwaway emails printed under required heading
    assert "Delete these throwaway auth users:" in output
    for email in result.throwaway_emails:
        assert email in output

    # Missing endpoints are explicitly noted rather than invented
    assert "GET /api/workouts/{id}" in output
    assert "DELETE /api/workouts/{id}/feedback" in output

    # Secrets, tokens, URL/key are never printed
    for token in rls_env["issued_tokens"].values():
        assert token not in output
    assert "refresh-secret" not in output
    assert settings.SUPABASE_KEY not in output
    assert settings.SUPABASE_URL not in output


@pytest.mark.parametrize(
    ("leak_method", "leak_path_suffix", "expected_attempt_hint"),
    [
        ("GET", "/api/exercises", "GET /api/exercises"),
        ("DELETE", "/api/exercises/", "DELETE /api/exercises/{id}"),
        ("GET", "/api/routines/", "GET /api/routines/{id}"),
        ("GET", "/api/routines", "GET /api/routines"),
        ("GET", "/api/workouts/active", "GET /api/workouts/active"),
        ("GET", "/api/workouts/calendar", "GET /api/workouts/calendar"),
        ("GET", "/api/workouts/recovery", "GET /api/workouts/recovery"),
        ("POST", "/feedback", "POST /api/workouts/{id}/feedback"),
    ],
)
def test_rls_check_detects_api_leak_and_never_prints_secrets(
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
                if leak_path_suffix == "/api/exercises" and url == "/api/exercises":
                    res = self._wrapped.request(method, url, **kwargs)
                    data = res.json()
                    ex_rows = rls_env["fake_db"].tables.get("exercises", [])
                    a_custom = [
                        e for e in ex_rows
                        if e.get("user_id") == "rls-user-1"
                        and e.get("name", "").startswith("RLS Check Press")
                    ]
                    if a_custom:
                        data.append(
                            {
                                "id": a_custom[0]["id"],
                                "name": a_custom[0]["name"],
                                "muscle_group": "chest",
                                "equipment": "barbell",
                                "is_archived": False,
                            }
                        )
                    return httpx.Response(200, json=data)
                if leak_path_suffix == "/api/exercises/" and url.startswith("/api/exercises/"):
                    return httpx.Response(200, json={"deleted": secret_marker})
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
                    return httpx.Response(200, json={"dates": ["2026-12-12"]})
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
    result = run_rls_check(
        LeakyClient(inner_client),
        postgrest_client=rls_env["pg_client"],
        out=buf,
    )
    output = buf.getvalue()

    assert result.passed is False
    assert result.exit_code == 1
    assert any(expected_attempt_hint in f for f in result.failures), result.failures
    assert result.cleanup_ok is True
    assert "Delete these throwaway auth users:" in output

    assert secret_marker not in output
    assert all(secret_marker not in f for f in result.failures)
    for token in issued_tokens.values():
        assert token not in output


@pytest.mark.parametrize("table", [
    "routines",
    "routine_exercises",
    "workout_sessions",
    "workout_sets_logged",
    "workout_feedback",
])
@pytest.mark.parametrize("method", ["GET", "PATCH", "DELETE"])
def test_rls_check_detects_postgrest_leak_when_rls_disabled(rls_env, table, method):
    pg_client = FakePostgrestClient(
        rls_env["fake_db"],
        rls_env["token_to_uid"],
        expected_apikey=settings.SUPABASE_KEY,
        rls_disabled_targets={(table, method)},
    )
    buf = io.StringIO()
    result = run_rls_check(
        rls_env["client"],
        postgrest_client=pg_client,
        out=buf,
    )
    output = buf.getvalue()

    assert result.passed is False
    assert result.exit_code == 1
    assert any("PostgREST" in f and table in f and method in f for f in result.failures), result.failures
    assert "Delete these throwaway auth users:" in output
    assert "Private A note" not in output
    assert settings.SUPABASE_KEY not in output
    for token in rls_env["issued_tokens"].values():
        assert token not in output


def test_rls_check_signup_202_then_signin_fails_prints_email_and_fails(monkeypatch):
    fake_db = FakeSupabase()

    async def fake_sign_up_202(user):
        return {"status": "confirmation_required"}

    async def fake_sign_in_fail(user):
        from fastapi import HTTPException
        raise HTTPException(status_code=401, detail="Invalid credentials")

    monkeypatch.setattr(auth_service, "sign_up", fake_sign_up_202)
    monkeypatch.setattr(auth_service, "sign_in", fake_sign_in_fail)
    app.dependency_overrides[get_supabase_client] = lambda: fake_db
    try:
        with TestClient(app) as client:
            buf = io.StringIO()
            result = run_rls_check(client, out=buf)
    finally:
        app.dependency_overrides.clear()

    output = buf.getvalue()
    assert result.passed is False
    assert result.exit_code == 1
    assert any("202" in f or "sign-in" in f.lower() for f in result.failures), result.failures
    assert len(result.throwaway_emails) == 1
    assert "Delete these throwaway auth users:" in output
    assert result.throwaway_emails[0] in output


def test_rls_check_runs_cleanup_and_prints_emails_when_check_raises(rls_env):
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
    result = run_rls_check(
        ExplodingClient(inner_client),
        postgrest_client=rls_env["pg_client"],
        out=buf,
    )
    output = buf.getvalue()

    assert result.passed is False
    assert result.exit_code == 1
    assert result.cleanup_ok is True
    assert any(p.startswith("/api/workouts/") for p in deleted_paths)
    assert any(p.startswith("/api/routines/") for p in deleted_paths)
    assert any(p.startswith("/api/exercises/") for p in deleted_paths)
    assert len(rls_env["signout_calls"]) == 2
    assert "Delete these throwaway auth users:" in output
    for email in result.throwaway_emails:
        assert email in output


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
    result = run_rls_check(
        FailingCleanupClient(inner_client),
        postgrest_client=rls_env["pg_client"],
        out=buf,
    )

    assert result.passed is True
    assert result.cleanup_ok is False
    assert result.cleanup_errors
    assert result.exit_code == 1
