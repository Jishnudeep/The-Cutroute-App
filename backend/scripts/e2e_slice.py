#!/usr/bin/env python3
"""CutRoute End-to-End Slice Verification Script.

Usage:
    uv run python backend/scripts/e2e_slice.py --base-url <url> [--token <token>]

Runs through the complete user workout logging slice:
1. Throwaway account creation & authentication
2. Profile bootstrap with timezone Asia/Kolkata
3. Exercise catalog creation (2 exercises)
4. Routine creation with target sets and reps
5. Workout start with idempotent client_id
6. 3 sets logged with duplicate client_id resend (verifying idempotency)
7. Workout finish (verifying sets_logged, duration, affected muscles)
8. Workout feedback submission (RPE and note)
9. Muscle recovery estimate check (trained muscles < 100%)
10. Calendar verification (local date present)
11. Previous exercise performance check
12. Cleanup of routine & custom exercises created in this run
"""

import argparse
from datetime import datetime
import os
import secrets
import sys
import time

import httpx

try:
    from backend.services.dates import today_in
except ImportError:
    # If run outside PYTHONPATH
    from datetime import date, timezone
    def today_in(tz_name: str) -> date:
        return datetime.now(timezone.utc).date()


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


def main() -> None:
    parser = argparse.ArgumentParser(description="CutRoute E2E Slice Verification")
    parser.add_argument(
        "--base-url",
        default="http://localhost:8000",
        help="Base URL of the CutRoute backend API",
    )
    parser.add_argument(
        "--token",
        default=None,
        help="Pre-existing Bearer token (bypasses signup)",
    )
    parser.add_argument(
        "--email",
        default=None,
        help="Custom test email to use",
    )
    parser.add_argument(
        "--password",
        default=None,
        help="Custom test password to use",
    )
    parser.add_argument(
        "--jwt-secret",
        default=None,
        help="Secret to mint test JWT locally if confirmation is enabled",
    )
    args = parser.parse_args()

    base_url = args.base_url.rstrip("/")
    timestamp = int(time.time())
    email = args.email or f"slice-{timestamp}@example.invalid"
    password = args.password or (secrets.token_urlsafe(16) + "Aa1!")
    tz_name = "Asia/Kolkata"

    print(f"=== CutRoute E2E Slice Test ===")
    print(f"Target URL: {base_url}")
    print(f"User: {email} (password hidden)")
    print(f"Timezone: {tz_name}")

    client = httpx.Client(base_url=base_url, timeout=30.0)

    token = args.token
    if not token:
        # Step 1: Sign up
        print("\n[Step 1/11] Authenticating...")
        signup_res = client.post(
            "/api/auth/signup",
            json={"email": email, "password": password},
        )
        if signup_res.status_code in (200, 201) and "access_token" in signup_res.json():
            token = signup_res.json()["access_token"]
            print("  Signed up successfully and received access token.")
        elif signup_res.status_code == 202:
            print("  Signup returned 202 (confirmation required). Attempting sign in...")
            signin_res = client.post(
                "/api/auth/signin",
                json={"email": email, "password": password},
            )
            if signin_res.status_code == 200 and "access_token" in signin_res.json():
                token = signin_res.json()["access_token"]
                print("  Signed in successfully.")
            else:
                jwt_secret = args.jwt_secret or os.environ.get("SUPABASE_JWT_SECRET")
                if jwt_secret:
                    print("  Minting local HS256 test token using provided JWT secret...")
                    token = generate_test_jwt(f"user-slice-{timestamp}", jwt_secret)
                else:
                    print(f"  ERROR: Signup returned 202 and signin failed ({signin_res.status_code}).")
                    print("  Provide --token or --jwt-secret to authenticate.")
                    sys.exit(1)
        else:
            jwt_secret = args.jwt_secret or os.environ.get("SUPABASE_JWT_SECRET")
            if jwt_secret:
                print(f"  Signup failed ({signup_res.status_code}). Minting local test token...")
                token = generate_test_jwt(f"user-slice-{timestamp}", jwt_secret)
            else:
                print(f"  ERROR: Signup failed with code {signup_res.status_code}: {signup_res.text}")
                sys.exit(1)

    headers = {
        "Authorization": f"Bearer {token}",
        "X-Timezone": tz_name,
        "Content-Type": "application/json",
    }

    # Step 2: Profile Bootstrap
    print("\n[Step 2/11] Bootstrapping profile with X-Timezone...")
    res = client.get("/api/profiles/me", headers=headers)
    assert res.status_code == 200, f"Expected 200, got {res.status_code}: {res.text}"
    profile = res.json()
    assert profile.get("timezone") == tz_name, (
        f"Expected timezone {tz_name}, got {profile.get('timezone')}"
    )
    print(f"  Profile bootstrapped: id={profile.get('user_id')}, timezone={profile.get('timezone')}")

    # Step 3: Create two exercises
    print("\n[Step 3/11] Creating two catalog exercises...")
    ex1_payload = {
        "name": f"Slice Bench Press {timestamp}",
        "muscle_group": "chest",
        "equipment": "barbell",
    }
    res = client.post("/api/exercises", json=ex1_payload, headers=headers)
    assert res.status_code in (200, 201), f"Create exercise 1 failed ({res.status_code}): {res.text}"
    ex1 = res.json()
    ex1_id = ex1["id"]
    print(f"  Created exercise 1: {ex1['name']} ({ex1['muscle_group']}) -> id={ex1_id}")

    ex2_payload = {
        "name": f"Slice Pull Up {timestamp}",
        "muscle_group": "lats",
        "equipment": "bodyweight",
    }
    res = client.post("/api/exercises", json=ex2_payload, headers=headers)
    assert res.status_code in (200, 201), f"Create exercise 2 failed ({res.status_code}): {res.text}"
    ex2 = res.json()
    ex2_id = ex2["id"]
    print(f"  Created exercise 2: {ex2['name']} ({ex2['muscle_group']}) -> id={ex2_id}")

    # Step 4: Create a routine
    print("\n[Step 4/11] Creating a routine...")
    routine_payload = {
        "name": f"Slice Push & Pull {timestamp}",
        "notes": "E2E verification routine",
        "exercises": [
            {
                "exercise_id": ex1_id,
                "sort_order": 1,
                "target_sets": 3,
                "target_reps_min": 8,
                "target_reps_max": 12,
                "start_weight_kg": 60.0,
            },
            {
                "exercise_id": ex2_id,
                "sort_order": 2,
                "target_sets": 3,
                "target_reps_min": 6,
                "target_reps_max": 10,
                "start_weight_kg": 0.0,
            },
        ],
    }
    res = client.post("/api/routines", json=routine_payload, headers=headers)
    assert res.status_code in (200, 201), f"Create routine failed ({res.status_code}): {res.text}"
    routine = res.json()
    routine_id = routine["id"]
    print(f"  Created routine: {routine['name']} -> id={routine_id}")

    # Step 5: Start a workout
    print("\n[Step 5/11] Starting a workout session...")
    workout_client_id = f"slice-workout-{timestamp}"
    res = client.post(
        "/api/workouts/start",
        json={"client_id": workout_client_id, "routine_id": routine_id},
        headers=headers,
    )
    assert res.status_code in (200, 201), f"Start workout failed ({res.status_code}): {res.text}"
    session = res.json()
    session_id = session["id"]
    print(f"  Workout started: session_id={session_id}, local_date={session.get('local_date')}")

    # Step 6: Log three sets (with duplicate resend)
    print("\n[Step 6/11] Logging sets (including idempotent duplicate client_id)...")
    set1_client_id = f"slice-set-1-{timestamp}"
    set1_data = {
        "client_id": set1_client_id,
        "exercise_id": ex1_id,
        "set_number": 1,
        "reps": 10,
        "weight_kg": 60.0,
        "completed": True,
    }
    res = client.post(f"/api/workouts/{session_id}/sets", json=set1_data, headers=headers)
    assert res.status_code in (200, 201), f"Log set 1 failed ({res.status_code}): {res.text}"
    print("  Set 1 logged successfully.")

    # Resend Set 1 with same client_id (Review Focus 1 - Idempotency)
    print("  Resending Set 1 with identical client_id...")
    res_dup = client.post(f"/api/workouts/{session_id}/sets", json=set1_data, headers=headers)
    assert res_dup.status_code in (200, 201), f"Duplicate set 1 failed ({res_dup.status_code}): {res_dup.text}"
    print("  Duplicate Set 1 request accepted idempotently.")

    # Set 2
    set2_client_id = f"slice-set-2-{timestamp}"
    set2_data = {
        "client_id": set2_client_id,
        "exercise_id": ex1_id,
        "set_number": 2,
        "reps": 8,
        "weight_kg": 62.5,
        "completed": True,
    }
    res = client.post(f"/api/workouts/{session_id}/sets", json=set2_data, headers=headers)
    assert res.status_code in (200, 201), f"Log set 2 failed ({res.status_code}): {res.text}"
    print("  Set 2 logged successfully.")

    # Set 3
    set3_client_id = f"slice-set-3-{timestamp}"
    set3_data = {
        "client_id": set3_client_id,
        "exercise_id": ex2_id,
        "set_number": 1,
        "reps": 8,
        "weight_kg": 0.0,
        "completed": True,
    }
    res = client.post(f"/api/workouts/{session_id}/sets", json=set3_data, headers=headers)
    assert res.status_code in (200, 201), f"Log set 3 failed ({res.status_code}): {res.text}"
    print("  Set 3 logged successfully.")

    # Verify active session has exactly 3 sets (not 4)
    res_active = client.get("/api/workouts/active", headers=headers)
    assert res_active.status_code == 200, f"Get active workout failed ({res_active.status_code}): {res_active.text}"
    active_data = res_active.json()
    logged_sets = active_data.get("sets", [])
    assert len(logged_sets) == 3, f"Expected exactly 3 sets (deduplication check), got {len(logged_sets)}"
    print(f"  Active session verified: exactly {len(logged_sets)} sets logged (duplicate was deduplicated).")

    # Step 7: Finish workout
    print("\n[Step 7/11] Finishing workout session...")
    res = client.put(f"/api/workouts/{session_id}/finish", headers=headers)
    assert res.status_code == 200, f"Finish workout failed ({res.status_code}): {res.text}"
    finish_result = res.json()
    assert finish_result.get("sets_logged") == 3, f"Expected sets_logged=3, got {finish_result.get('sets_logged')}"
    assert finish_result.get("duration_minutes") is not None, "Missing duration_minutes"
    muscles = set(finish_result.get("muscle_groups", []))
    assert "chest" in muscles, f"Expected 'chest' in muscle_groups, got {muscles}"
    assert "lats" in muscles, f"Expected 'lats' in muscle_groups, got {muscles}"
    print(f"  Finish verified: sets_logged={finish_result['sets_logged']}, duration={finish_result['duration_minutes']}m, muscles={muscles}")

    # Step 8: Post feedback
    print("\n[Step 8/11] Submitting workout feedback...")
    feedback_payload = {
        "rpe": 8,
        "private_note": "Felt strong during slice test run.",
    }
    res = client.post(f"/api/workouts/{session_id}/feedback", json=feedback_payload, headers=headers)
    assert res.status_code in (200, 201), f"Submit feedback failed ({res.status_code}): {res.text}"
    print("  Feedback submitted successfully (RPE=8).")

    # Step 9: Read recovery estimate
    print("\n[Step 9/11] Reading muscle recovery estimate...")
    res = client.get("/api/workouts/recovery", headers=headers)
    assert res.status_code == 200, f"Get recovery failed ({res.status_code}): {res.text}"
    recovery_list = res.json()
    assert len(recovery_list) == 16, f"Expected 16 muscle groups, got {len(recovery_list)}"
    recovery_by_muscle = {r["muscle_group"]: r["recovery_pct"] for r in recovery_list}

    # Trained muscles should have recovery < 100%
    assert recovery_by_muscle["chest"] < 100.0, (
        f"Expected chest recovery < 100, got {recovery_by_muscle['chest']}"
    )
    assert recovery_by_muscle["lats"] < 100.0, (
        f"Expected lats recovery < 100, got {recovery_by_muscle['lats']}"
    )
    # Untrained muscle should be 100%
    assert recovery_by_muscle["calves"] == 100.0, (
        f"Expected calves recovery == 100, got {recovery_by_muscle['calves']}"
    )
    print(f"  Recovery verified: chest={recovery_by_muscle['chest']:.1f}%, lats={recovery_by_muscle['lats']:.1f}%, calves={recovery_by_muscle['calves']:.1f}%")

    # Step 10: Read calendar
    print("\n[Step 10/11] Reading calendar history...")
    today_date = today_in(tz_name)
    month_str = today_date.strftime("%Y-%m")
    today_local = today_date.strftime("%Y-%m-%d")

    res = client.get(f"/api/workouts/calendar?month={month_str}", headers=headers)
    assert res.status_code == 200, f"Get calendar failed ({res.status_code}): {res.text}"
    calendar_dates = res.json().get("dates", [])
    # Parse dates to compare local dates YYYY-MM-DD
    parsed_dates = [d.split("T")[0] for d in calendar_dates]
    assert today_local in parsed_dates, (
        f"Expected local date {today_local} in calendar dates {parsed_dates}"
    )
    print(f"  Calendar verified: {today_local} present in {month_str} calendar.")

    # Step 11: Read previous for exercise 1
    print("\n[Step 11/11] Reading previous performance for exercise 1...")
    res = client.get(f"/api/exercises/{ex1_id}/previous", headers=headers)
    assert res.status_code == 200, f"Get previous failed ({res.status_code}): {res.text}"
    prev_data = res.json()
    assert prev_data is not None, "Expected previous sets data, got None"
    prev_sets = prev_data.get("sets", [])
    assert len(prev_sets) == 2, f"Expected 2 previous sets for exercise 1, got {len(prev_sets)}"
    print(f"  Previous verified: {len(prev_sets)} sets recorded from completed session.")

    # Cleanup created routine and exercises
    print("\n[Cleanup] Cleaning up created routine and exercises...")
    res_del_routine = client.delete(f"/api/routines/{routine_id}", headers=headers)
    assert res_del_routine.status_code in (200, 204), f"Delete routine failed: {res_del_routine.text}"
    res_del_ex1 = client.delete(f"/api/exercises/{ex1_id}", headers=headers)
    assert res_del_ex1.status_code in (200, 204), f"Delete ex1 failed: {res_del_ex1.text}"
    res_del_ex2 = client.delete(f"/api/exercises/{ex2_id}", headers=headers)
    assert res_del_ex2.status_code in (200, 204), f"Delete ex2 failed: {res_del_ex2.text}"
    print("  Cleanup successful.")

    print("\n=== CutRoute E2E Slice Test: ALL CHECKS PASSED ===")
    sys.exit(0)


if __name__ == "__main__":
    main()
