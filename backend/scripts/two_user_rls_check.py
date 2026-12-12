#!/usr/bin/env python3
"""CutRoute Two-User Row-Level-Security (RLS) Verification Script.

Usage:
    uv run python backend/scripts/two_user_rls_check.py --base-url <url>

Signs up two throwaway users (A and B) through the backend HTTP API.
User A creates a routine, starts a workout session, logs a set, finishes the
session, and submits feedback. User B attempts to read, update, and delete A's
routine, workout session, sets, and feedback across every router endpoint that
touches those four resource types.

HARD RULE: Never run this script against the live Supabase project or any real
backend URL without explicit owner approval.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass, field
from datetime import datetime, timezone
import os
import secrets
import sys
import time
from typing import Any, TextIO
import uuid

import httpx

try:
    from backend.services.dates import today_in
except ImportError:
    from datetime import date

    def today_in(tz_name: str) -> date:
        return datetime.now(timezone.utc).date()


MISSING_ENDPOINTS: tuple[str, ...] = (
    "GET /api/workouts/{id} (no single workout read endpoint in workouts router)",
    "PUT /api/workouts/{id} (no general workout update endpoint; only PUT /api/workouts/{id}/finish exists)",
    "GET /api/workouts/{id}/sets, PUT /api/workouts/{id}/sets/{set_id}, DELETE /api/workouts/{id}/sets/{set_id} (no standalone set read/update/delete endpoints)",
    "GET /api/workouts/{id}/feedback, PUT /api/workouts/{id}/feedback, DELETE /api/workouts/{id}/feedback (no feedback read/update/delete endpoints)",
    "User account deletion (no user-delete endpoint in auth/profiles routers; deleting auth.users requires service_role)",
)


@dataclass
class RlsCheckResult:
    passed: bool
    cleanup_ok: bool
    failures: list[str] = field(default_factory=list)
    cleanup_errors: list[str] = field(default_factory=list)
    checks_run: int = 0
    missing_endpoints: list[str] = field(default_factory=list)

    @property
    def exit_code(self) -> int:
        if self.passed and self.cleanup_ok and not self.failures and not self.cleanup_errors:
            return 0
        return 1


def generate_test_jwt(user_id: str, secret: str) -> str:
    from jose import jwt

    payload = {
        "sub": user_id,
        "aud": "authenticated",
        "role": "authenticated",
        "email": f"{user_id}@example.invalid",
        "exp": int(time.time()) + 3600,
        "iat": int(time.time()),
    }
    return jwt.encode(payload, secret, algorithm="HS256")


def _auth_headers(token: str, tz_name: str) -> dict[str, str]:
    return {
        "Authorization": f"Bearer {token}",
        "X-Timezone": tz_name,
        "Content-Type": "application/json",
    }


def _authenticate_throwaway_user(
    client: Any,
    label: str,
    email: str,
    password: str,
    jwt_secret: str | None,
    out: TextIO,
) -> str:
    signup_res = client.post(
        "/api/auth/signup",
        json={"email": email, "password": password},
    )
    if signup_res.status_code in (200, 201):
        data = signup_res.json()
        if isinstance(data, dict) and data.get("access_token"):
            print(f"  User {label} signed up ({email}).", file=out)
            return str(data["access_token"])

    if signup_res.status_code == 202:
        signin_res = client.post(
            "/api/auth/signin",
            json={"email": email, "password": password},
        )
        if signin_res.status_code == 200:
            data = signin_res.json()
            if isinstance(data, dict) and data.get("access_token"):
                print(f"  User {label} signed in after 202 ({email}).", file=out)
                return str(data["access_token"])

    if jwt_secret:
        print(
            f"  User {label} signup returned HTTP {signup_res.status_code}; "
            "minting local HS256 test token.",
            file=out,
        )
        return generate_test_jwt(f"rls-{label.lower()}-{int(time.time())}", jwt_secret)

    raise RuntimeError(
        f"Authentication failed for throwaway user {label}: HTTP {signup_res.status_code}"
    )


def run_rls_check(
    client: Any,
    *,
    token_a: str | None = None,
    token_b: str | None = None,
    jwt_secret: str | None = None,
    tz_name: str = "Asia/Kolkata",
    out: TextIO = sys.stdout,
) -> RlsCheckResult:
    timestamp = int(time.time())
    suffix = secrets.token_hex(4)
    email_a = f"rls-a-{timestamp}-{suffix}@example.invalid"
    email_b = f"rls-b-{timestamp}-{suffix}@example.invalid"
    password_a = secrets.token_urlsafe(16) + "Aa1!"
    password_b = secrets.token_urlsafe(16) + "Aa1!"

    failures: list[str] = []
    cleanup_errors: list[str] = []
    checks_run = 0

    def record_failure(attempt: str, reason: str) -> None:
        msg = f"FAIL [{attempt}]: {reason}"
        failures.append(msg)
        print(f"  {msg}", file=out)

    def record_pass(attempt: str, detail: str) -> None:
        print(f"  PASS [{attempt}]: {detail}", file=out)

    def check_404(attempt: str, res: httpx.Response) -> None:
        nonlocal checks_run
        checks_run += 1
        if res.status_code == 404:
            record_pass(attempt, "blocked with HTTP 404")
        else:
            record_failure(attempt, f"expected HTTP 404, got HTTP {res.status_code}")

    def check_empty_list(attempt: str, res: httpx.Response) -> None:
        nonlocal checks_run
        checks_run += 1
        if res.status_code != 200:
            record_failure(attempt, f"expected HTTP 200 with [], got HTTP {res.status_code}")
            return
        data = res.json()
        if isinstance(data, list) and len(data) == 0:
            record_pass(attempt, "returned empty list []")
        elif isinstance(data, list):
            record_failure(attempt, f"expected empty list [], got {len(data)} item(s)")
        else:
            record_failure(attempt, f"expected JSON list, got {type(data).__name__}")

    def check_null_body(attempt: str, res: httpx.Response) -> None:
        nonlocal checks_run
        checks_run += 1
        if res.status_code != 200:
            record_failure(attempt, f"expected HTTP 200 with null, got HTTP {res.status_code}")
            return
        if res.json() is None:
            record_pass(attempt, "returned null")
        else:
            record_failure(attempt, "expected null body, got non-empty payload")

    ex_id: str | None = None
    routine_id: str | None = None
    session_id: str | None = None
    session_finished = False
    active_token_a = token_a
    active_token_b = token_b

    print("=== CutRoute Two-User RLS Check ===", file=out)
    print(f"Timezone: {tz_name}", file=out)

    try:
        print("\n[1/5] Authenticating throwaway users A and B...", file=out)
        if not active_token_a:
            active_token_a = _authenticate_throwaway_user(
                client, "A", email_a, password_a, jwt_secret, out
            )
        if not active_token_b:
            active_token_b = _authenticate_throwaway_user(
                client, "B", email_b, password_b, jwt_secret, out
            )

        headers_a = _auth_headers(active_token_a, tz_name)
        headers_b = _auth_headers(active_token_b, tz_name)

        # Bootstrap B's profile as well so B is a normal authenticated user
        res_b_prof = client.get("/api/profiles/me", headers=headers_b)
        if res_b_prof.status_code != 200:
            raise RuntimeError(f"User B profile bootstrap failed: HTTP {res_b_prof.status_code}")

        print("\n[2/5] User A creates exercise, routine, workout session, and set...", file=out)
        res = client.get("/api/profiles/me", headers=headers_a)
        if res.status_code != 200:
            raise RuntimeError(f"User A profile bootstrap failed: HTTP {res.status_code}")

        res = client.post(
            "/api/exercises",
            json={
                "name": f"RLS Check Press {timestamp}-{suffix}",
                "muscle_group": "chest",
                "equipment": "barbell",
            },
            headers=headers_a,
        )
        if res.status_code not in (200, 201):
            raise RuntimeError(f"User A create exercise failed: HTTP {res.status_code}")
        ex_id = res.json()["id"]

        routine_name = f"RLS Check Routine {timestamp}-{suffix}"
        res = client.post(
            "/api/routines",
            json={
                "name": routine_name,
                "notes": "User A private routine",
                "exercises": [
                    {
                        "exercise_id": ex_id,
                        "sort_order": 1,
                        "target_sets": 3,
                        "target_reps_min": 8,
                        "target_reps_max": 12,
                        "start_weight_kg": 60.0,
                    }
                ],
            },
            headers=headers_a,
        )
        if res.status_code not in (200, 201):
            raise RuntimeError(f"User A create routine failed: HTTP {res.status_code}")
        routine_id = res.json()["id"]

        res = client.post(
            "/api/workouts/start",
            json={"client_id": str(uuid.uuid4()), "routine_id": routine_id},
            headers=headers_a,
        )
        if res.status_code not in (200, 201):
            raise RuntimeError(f"User A start workout failed: HTTP {res.status_code}")
        session_id = res.json()["id"]

        set1_client_id = str(uuid.uuid4())
        res = client.post(
            f"/api/workouts/{session_id}/sets",
            json={
                "client_id": set1_client_id,
                "exercise_id": ex_id,
                "set_number": 1,
                "reps": 10,
                "weight_kg": 60.0,
                "completed": True,
            },
            headers=headers_a,
        )
        if res.status_code not in (200, 201):
            raise RuntimeError(f"User A log set failed: HTTP {res.status_code}")

        print("\n[3/5] User B attempts to read/update/delete A's routine & active session/sets...", file=out)
        # Routine checks
        check_empty_list("Routine list GET /api/routines", client.get("/api/routines", headers=headers_b))
        check_404(
            "Routine read GET /api/routines/{id}",
            client.get(f"/api/routines/{routine_id}", headers=headers_b),
        )
        check_404(
            "Routine update PUT /api/routines/{id}",
            client.put(
                f"/api/routines/{routine_id}",
                json={"name": "Hijacked by B"},
                headers=headers_b,
            ),
        )

        # DELETE /api/routines/{id} returns 204 (empty body) or 404; verify A's routine remains intact.
        del_routine_attempt = "Routine delete DELETE /api/routines/{id}"
        checks_run += 1
        res_del_b = client.delete(f"/api/routines/{routine_id}", headers=headers_b)
        if res_del_b.status_code not in (204, 404) or (res_del_b.status_code == 204 and res_del_b.content):
            record_failure(
                del_routine_attempt,
                f"expected HTTP 404 or empty 204, got HTTP {res_del_b.status_code}",
            )
        else:
            res_verify_a = client.get(f"/api/routines/{routine_id}", headers=headers_a)
            if res_verify_a.status_code != 200 or res_verify_a.json().get("name") != routine_name:
                record_failure(
                    del_routine_attempt,
                    "User A's routine was altered or deleted by User B",
                )
            else:
                record_pass(
                    del_routine_attempt,
                    f"blocked (HTTP {res_del_b.status_code}; User A's routine intact)",
                )

        # Active workout & sets checks while A's session is in_progress
        check_null_body(
            "Active workout read GET /api/workouts/active",
            client.get("/api/workouts/active", headers=headers_b),
        )
        check_404(
            "Set log into A's active session POST /api/workouts/{id}/sets",
            client.post(
                f"/api/workouts/{session_id}/sets",
                json={
                    "client_id": str(uuid.uuid4()),
                    "exercise_id": ex_id,
                    "set_number": 2,
                    "reps": 5,
                    "weight_kg": 100.0,
                    "completed": True,
                },
                headers=headers_b,
            ),
        )
        check_404(
            "Set idempotency collision POST /api/workouts/{id}/sets",
            client.post(
                f"/api/workouts/{session_id}/sets",
                json={
                    "client_id": set1_client_id,
                    "exercise_id": ex_id,
                    "set_number": 1,
                    "reps": 10,
                    "weight_kg": 60.0,
                    "completed": True,
                },
                headers=headers_b,
            ),
        )
        check_404(
            "Active session finish PUT /api/workouts/{id}/finish",
            client.put(f"/api/workouts/{session_id}/finish", headers=headers_b),
        )
        check_404(
            "Active session cancel DELETE /api/workouts/{id}",
            client.delete(f"/api/workouts/{session_id}", headers=headers_b),
        )

        print("\n[4/5] User A finishes session & submits feedback; B attacks completed resources...", file=out)
        res_finish_a = client.put(f"/api/workouts/{session_id}/finish", headers=headers_a)
        if res_finish_a.status_code != 200:
            raise RuntimeError(f"User A finish workout failed: HTTP {res_finish_a.status_code}")
        session_finished = True
        if res_finish_a.json().get("sets_logged") != 1:
            record_failure(
                "Session integrity sets_logged",
                f"expected 1 set logged by A, got {res_finish_a.json().get('sets_logged')}",
            )

        res_fb_a = client.post(
            f"/api/workouts/{session_id}/feedback",
            json={"rpe": 8, "private_note": "Private A note"},
            headers=headers_a,
        )
        if res_fb_a.status_code not in (200, 201):
            raise RuntimeError(f"User A submit feedback failed: HTTP {res_fb_a.status_code}")

        # Calendar & History checks
        month_str = today_in(tz_name).strftime("%Y-%m")
        cal_attempt = "Workout calendar GET /api/workouts/calendar"
        checks_run += 1
        res_cal_b = client.get(f"/api/workouts/calendar?month={month_str}", headers=headers_b)
        if res_cal_b.status_code != 200:
            record_failure(cal_attempt, f"expected HTTP 200, got HTTP {res_cal_b.status_code}")
        else:
            dates = res_cal_b.json().get("dates")
            if dates == []:
                record_pass(cal_attempt, "returned empty dates []")
            else:
                count = len(dates) if isinstance(dates, list) else "non-list"
                record_failure(cal_attempt, f"expected empty dates [], got {count}")

        check_empty_list(
            "Workout history GET /api/workouts/history",
            client.get("/api/workouts/history?days=30", headers=headers_b),
        )
        check_404(
            "Completed session finish PUT /api/workouts/{id}/finish",
            client.put(f"/api/workouts/{session_id}/finish", headers=headers_b),
        )
        check_404(
            "Completed session cancel DELETE /api/workouts/{id}",
            client.delete(f"/api/workouts/{session_id}", headers=headers_b),
        )
        check_404(
            "Completed session set log POST /api/workouts/{id}/sets",
            client.post(
                f"/api/workouts/{session_id}/sets",
                json={
                    "client_id": str(uuid.uuid4()),
                    "exercise_id": ex_id,
                    "set_number": 2,
                    "reps": 8,
                    "weight_kg": 60.0,
                    "completed": True,
                },
                headers=headers_b,
            ),
        )
        check_404(
            "Exercise previous sets GET /api/exercises/{id}/previous",
            client.get(f"/api/exercises/{ex_id}/previous", headers=headers_b),
        )
        check_404(
            "Exercise sets history GET /api/exercises/{id}/history",
            client.get(f"/api/exercises/{ex_id}/history", headers=headers_b),
        )
        check_404(
            "Feedback submit POST /api/workouts/{id}/feedback",
            client.post(
                f"/api/workouts/{session_id}/feedback",
                json={"rpe": 9, "private_note": "B hijack"},
                headers=headers_b,
            ),
        )

        # Recovery check: B must not see A's feedback/recovery impact
        rec_attempt = "Recovery read GET /api/workouts/recovery"
        checks_run += 1
        res_rec_b = client.get("/api/workouts/recovery", headers=headers_b)
        if res_rec_b.status_code != 200:
            record_failure(rec_attempt, f"expected HTTP 200, got HTTP {res_rec_b.status_code}")
        else:
            rows = res_rec_b.json()
            leaked = [
                r
                for r in (rows if isinstance(rows, list) else [])
                if r.get("last_session_id") is not None
                or r.get("last_rpe") is not None
                or r.get("recovery_pct") != 100.0
            ]
            if not isinstance(rows, list):
                record_failure(rec_attempt, "expected JSON list")
            elif leaked:
                record_failure(
                    rec_attempt,
                    f"expected baseline 100% recovery with no session, found {len(leaked)} modified group(s)",
                )
            else:
                record_pass(rec_attempt, "returned clean 100% baseline with no session data")

        print("\n[5/5] Endpoints not present in backend routers (not invented):", file=out)
        for note in MISSING_ENDPOINTS:
            print(f"  - {note}", file=out)

    except Exception as exc:
        record_failure("Script execution", f"{type(exc).__name__}: {exc}")

    finally:
        print("\n[Cleanup] Deleting created resources and signing out...", file=out)
        if active_token_a:
            headers_a = _auth_headers(active_token_a, tz_name)
            if session_id and not session_finished:
                try:
                    res = client.delete(f"/api/workouts/{session_id}", headers=headers_a)
                    if res.status_code not in (200, 204, 404, 409):
                        cleanup_errors.append(
                            f"Cancel workout session returned HTTP {res.status_code}"
                        )
                except Exception as exc:
                    cleanup_errors.append(f"Cancel workout session failed: {type(exc).__name__}")

            if routine_id:
                try:
                    res = client.delete(f"/api/routines/{routine_id}", headers=headers_a)
                    if res.status_code not in (200, 204):
                        cleanup_errors.append(
                            f"Delete routine returned HTTP {res.status_code}"
                        )
                except Exception as exc:
                    cleanup_errors.append(f"Delete routine failed: {type(exc).__name__}")

            if ex_id:
                try:
                    res = client.delete(f"/api/exercises/{ex_id}", headers=headers_a)
                    if res.status_code not in (200, 204):
                        cleanup_errors.append(
                            f"Delete exercise returned HTTP {res.status_code}"
                        )
                except Exception as exc:
                    cleanup_errors.append(f"Delete exercise failed: {type(exc).__name__}")

            try:
                res = client.post("/api/auth/signout", headers=headers_a)
                if res.status_code not in (200, 204):
                    cleanup_errors.append(f"Signout user A returned HTTP {res.status_code}")
            except Exception as exc:
                cleanup_errors.append(f"Signout user A failed: {type(exc).__name__}")

        if active_token_b:
            headers_b = _auth_headers(active_token_b, tz_name)
            try:
                res = client.post("/api/auth/signout", headers=headers_b)
                if res.status_code not in (200, 204):
                    cleanup_errors.append(f"Signout user B returned HTTP {res.status_code}")
            except Exception as exc:
                cleanup_errors.append(f"Signout user B failed: {type(exc).__name__}")

        print(
            "  Note: matches e2e_slice.py cleanup (auth.users accounts are not deleted because "
            "no user-deletion endpoint exists and deleting auth.users requires service_role).",
            file=out,
        )
        if cleanup_errors:
            for err in cleanup_errors:
                print(f"  CLEANUP ERROR: {err}", file=out)
        else:
            print("  Cleanup succeeded.", file=out)

    cleanup_ok = len(cleanup_errors) == 0
    passed = len(failures) == 0
    result = RlsCheckResult(
        passed=passed,
        cleanup_ok=cleanup_ok,
        failures=failures,
        cleanup_errors=cleanup_errors,
        checks_run=checks_run,
        missing_endpoints=list(MISSING_ENDPOINTS),
    )

    if result.exit_code == 0:
        print(f"\n=== Two-User RLS Check: ALL {checks_run} CHECKS BLOCKED ===", file=out)
    else:
        print(
            f"\n=== Two-User RLS Check: FAILED ({len(failures)} check failure(s), "
            f"{len(cleanup_errors)} cleanup error(s)) ===",
            file=out,
        )
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description="CutRoute Two-User RLS Verification")
    parser.add_argument(
        "--base-url",
        default="http://localhost:8000",
        help="Base URL of the CutRoute backend API",
    )
    parser.add_argument(
        "--token-a",
        default=None,
        help="Pre-existing Bearer token for User A (bypasses signup)",
    )
    parser.add_argument(
        "--token-b",
        default=None,
        help="Pre-existing Bearer token for User B (bypasses signup)",
    )
    parser.add_argument(
        "--jwt-secret",
        default=None,
        help="Optional HS256 secret to mint local test JWTs when confirmation is enabled",
    )
    args = parser.parse_args()

    base_url = args.base_url.rstrip("/")
    jwt_secret = args.jwt_secret or os.environ.get("SUPABASE_JWT_SECRET")

    with httpx.Client(base_url=base_url, timeout=30.0) as client:
        result = run_rls_check(
            client,
            token_a=args.token_a,
            token_b=args.token_b,
            jwt_secret=jwt_secret,
        )
    return result.exit_code


if __name__ == "__main__":
    sys.exit(main())
