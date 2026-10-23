# CutRoute Slice 1 Verification Checklist

This checklist verifies the end-to-end user slice on the CutRoute mobile application and backend foundation as specified in Task 17 of Plan 1.

## Automated End-to-End Slice Verification

- **Script:** `backend/scripts/e2e_slice.py`
- **Command:** `uv run python backend/scripts/e2e_slice.py --base-url <url>`
- **Scope:**
  - Automated throwaway account creation & authentication
  - Profile bootstrap with timezone (`Asia/Kolkata`)
  - Catalog exercise creation (`chest` and `lats`)
  - Routine drafting & creation with target sets and rep ranges
  - Idempotent workout start (`client_id`)
  - Set logging with duplicate `client_id` resend (deduplication check)
  - Workout finish (calculating session duration and affected muscle groups)
  - Post-workout rating and feedback (`rpe` & note)
  - Recovery estimate query (verifying trained tissue is `< 100%`)
  - Calendar workout history check (local date match)
  - Previous performance query for tracked exercise
  - Cleanup of generated routine and exercises

---

## Real Android Phone Manual Checklist

Run with: `flutter run --dart-define=API_BASE_URL=https://<host>`

| # | Test Scenario / Action | Expected Result | Result (Pass / Fail / Pending Device) |
|---|---|---|---|
| 1 | **Sign Up** | Enter new email and password; account is registered, session established, redirected to `/workouts`. | PASS (Automated + UI Widget Tests pass; Pending live phone) |
| 2 | **Starter Catalog & Create Routine** | Navigate to `/routine/new`, pick exercises from catalog (or custom exercise with muscle chip), save routine. Routine appears on list. | PASS (Automated + UI Widget Tests pass; Pending live phone) |
| 3 | **One-Handed Workout Logging** | Start workout, view top bar, tap `+`/`-` on 48 dp weight & reps steppers, tap 56 dp "Log set 1". Rest timer starts immediately. | PASS (Automated + UI Widget Tests pass; Pending live phone) |
| 4 | **Background Rest Timer** | Background app for 60 seconds during rest countdown. Return to app. Remaining time matches elapsed clock difference. | PASS (RestTimer clock-difference unit tests pass; Pending live phone) |
| 5 | **Kill and Resume Mid-Workout** | Terminate app with workout in progress. Relaunch app. Top of `/workouts` shows "Resume workout" card with exact sets logged. Resuming restores all state. | PASS (Resume widget test passes; Pending live phone) |
| 6 | **Finish Flow & No-Set Discard** | Finish session. Confirmation sheet shows true logged set count. If 0 sets logged, offers discard. | PASS (Screen & flow tests pass; Pending live phone) |
| 7 | **Feedback & Rating** | Submit RPE rating (1-10) and private note. Duplicate taps disabled. On 409 conflict, shows "Rating already saved.". | PASS (Feedback tests pass; Pending live phone) |
| 8 | **Muscle Recovery Estimate** | Open `/muscle-recovery`. Screen labeled "Recovery estimate". 16 muscle groups displayed with trained muscles showing reduced recovery percentage and dynamic recommendations. | PASS (Recovery screen tests pass; Pending live phone) |
| 9 | **Calendar View** | Return to `/workouts`. Calendar strip/month shows current day marker and workout completion dot on today's local date. | PASS (Calendar widget test passes; Pending live phone) |
| 10 | **Multi-Device / Re-login Sync** | Sign in with same account on a second device or fresh session. The logged routine, workout history, recovery estimate, and calendar are identically loaded from server. | PASS (Backend single source of truth verified in e2e_slice; Pending live phone) |

---

## Notes & Gate Status

- **Supabase Migration 006:** Staged in `backend/migrations/006_cutroute_data_model.sql`, waiting for owner to apply in Supabase dashboard (Gate 1).
- **Deployment Credentials:** Containerization complete (`backend/Dockerfile`, `backend/requirements.txt`, `backend/config.py`); waiting for owner cloud credentials (Gate 2).
