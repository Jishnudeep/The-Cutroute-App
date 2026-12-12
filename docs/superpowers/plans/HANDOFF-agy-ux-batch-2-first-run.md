# Batch 2: an honest first run (review findings B2, H16)

Read `HANDOFF-agy-ux-fixes.md` first. Commit message: `fix: honest first run, onboarding saves, no invented numbers`

The owner decided this design (2026-12-12). Do exactly this, no alternatives:

1. After sign-up: onboarding saves what the user enters with the EXISTING `PUT /api/profiles/me` (no backend change). Every onboarding step has "Skip for now". Step counters are consistent. The user then lands on Workouts.
2. Dashboard tab: shows only the user's own saved numbers (current weight, target weight) plus "No workouts yet. Start your first one." with a button to Workouts. No 78.5 kg, no "-1.2 kg from last week", no "on track" quote, no daily score, no invented anything.
3. Nutrition, Cardio and AI Reviews stay in the bottom bar and open a plain "Coming soon" page. The sample screens stay in the code but are unreachable (do not delete them; later plans replace them).
4. Jargon is removed from welcome and onboarding copy.

## The problem today

Sign-up goes to `/onboarding` (`screens/onboarding_screen.dart`, "STEP 1 OF 3": gender, age, height, weight), then `/app-purpose` ("2 of 4", `screens/app_purpose_screen.dart`, choose a goal or "Tracking only"), then `/goal-details` ("3 of 4", `screens/goal_details_screen.dart`, objective, target weight, activity, "Calculate Plan"), then `/dashboard`. None of it is saved. The Dashboard (`screens/dashboard_screen.dart`) is sample data: "78.5 kg", "-1.2 kg from last week", "Great consistency! You're on track", "88% daily score". "Tracking only" skips straight to it. Copy says "basal metabolic rate", "atelier plan", "kinetic engine", "Define the Line", "ELITE PERFORMANCE".

## Acceptance

### A. Onboarding saves (no backend change)
1. Backend contract (read `backend/schemas/profiles.py`, `backend/schemas/common.py`, `backend/routers/profiles.py`; do NOT change them): `PUT /api/profiles/me` takes any subset of `gender` (`male`|`female`), `age`, `height_cm`, `weight_kg`, `goal` (`lose_fat`|`lose_weight`|`hypertrophy`|`maintenance`), `target_weight_kg`, `activity_level` (`sedentary`|`lightly_active`|`moderately_active`|`very_active`|`athlete`), `weekly_rate_kg`, `onboarding_completed`, and applies only the fields sent. Use the limits in `common.py` for client-side validation (plain messages under the field, e.g. "Enter an age between 13 and 100": use the real bounds).
2. Add a `ProfileRepository` (`features/profile/`) with `get()` and `update(Map)` over `ApiClient.getJson/putJson`, a typed `Profile` model (nullable fields), and a Riverpod provider. Keep the wire names exactly.
3. Save at each step when the user taps Next (partial update of just that step's fields): step 1 gender, age, height, weight; step 2 the chosen goal (or none for "Tracking only"); step 3 target weight and activity level. Do NOT call `calculate-plan` and do not show any calculated calories or macros anywhere (nutrition is a later plan); the final button on step 3 reads "Finish" (not "Calculate Plan") and sets `onboarding_completed: true`. "Skip for now" on any step also sets `onboarding_completed: true` and goes straight to `/workouts` (the user can fill the details later; do not block). "Tracking only" saves `onboarding_completed: true` and goes to `/workouts`.
4. On a failed save: show the shared `ErrorBanner` with the plain message and a Try again; the user's typed values stay; "Skip for now" still works. A button shows its loading state while saving (no double submit).
5. Step counters: "Step 1 of 3", "Step 2 of 3", "Step 3 of 3" on the three screens. "Tracking only" ends after step 2.
6. Returning users: signing in goes to `/workouts` as today. Do not force onboarding again.
7. Tests (through the real screens, fake `ProfileRepository` or fake adapter; each must fail on old code): sign up then fill step 1 then Next sends exactly `{gender, age, height_cm, weight_kg}`; the goal choice and target weight are sent; Skip sends `{onboarding_completed: true}` and lands on Workouts; "Tracking only" lands on Workouts; a failing save shows the banner and keeps the values; out-of-range age shows the inline message and sends nothing; counters read 1/3, 2/3, 3/3.

### B. Dashboard shows only the user's own data
8. Rewrite `dashboard_screen.dart` (keep the route `/dashboard`, the bottom nav and the app bar style; drop the stock avatar image): title "Today" or "Home"; a card with "Current weight" and "Target weight" from `GET /api/profiles/me` (show only the ones that are set, kg, one decimal); if neither is set, a line "Add your details to see them here." with a button "Add details" opening `/onboarding`; below it "No workouts yet. Start your first one." with a 56 dp button "Go to Workouts" (`/workouts`). If the user does have workouts this month (use the existing calendar provider for the current month), show "You trained N days this month." instead of the "No workouts yet" line, still with the button. Loading shows a spinner; a failed load shows the `ErrorBanner` with Try again. No other numbers anywhere.
9. Remove everything invented: grep `lib/` for `78.5`, `1.2 kg`, `on track`, `daily score`, `88%` on reachable screens. The old sample dashboard code may be deleted (it is replaced) but its tests must be replaced by real ones, not weakened.
10. Tests: with an empty profile the dashboard shows no digit sequence from the old sample and shows the "Add details" prompt; with `weight_kg: 82.0, target_weight_kg: 75.0` it shows "82.0 kg" and "75.0 kg"; "No workouts yet" and the button navigates to Workouts; calendar with workouts shows the count.

### C. Coming soon tabs
11. `/nutrition`, `/cardio`, `/ai-reviews` build a shared `ComingSoonScreen(title, message)` (with the bottom nav at the right index, an icon, the title, and a plain line such as "Nutrition tracking is coming soon. For now, Workouts is ready to use." with a "Go to Workouts" button, 48 dp). Leave the sample screen files and their tests in place, but they must be unreachable from the router and the nav (add a comment at the top of each saying "sample data, not wired, replaced in a later plan"). If keeping a sample screen's own tests is impractical because the route is gone, keep the screen test by pumping the screen widget directly.
12. Tests: each of the three routes shows "Coming soon" and none of the old sample strings; the bottom nav on them highlights the right tab.
13. The first-run copy must not present any sample number as the user's. Also check `muscle_recovery_screen.dart` and the Workouts home do not show invented numbers (recovery with no workouts is handled in a later batch; just do not make it worse).

### D. Copy
14. Plain-language rewrites (keep them short): welcome headline and sub-line say what the app does ("Track your workouts and see how well you recover."); remove "ELITE PERFORMANCE", the gradient-word headline, "break your plateaus"; sign-up headline "Create your account" (remove "Define the Line", "aggressive, calculated caloric deficit"); onboarding: "Tell us about you" with "This helps us tailor CutRoute to you. You can change it later." (remove "basal metabolic rate", "atelier", "kinetic engine", "YOU CAN ALWAYS UPDATE THIS DATA LATER IN PROFILE SETTINGS" since there is no profile screen yet: say "You can add this later."); app purpose and goal screens: plain sentences, no jargon.
15. Test: a table-driven test over the welcome, sign-up, onboarding, app-purpose and goal screens asserting none of these strings appear: `atelier`, `kinetic`, `basal metabolic`, `elite`, `plateau`, `Define the Line`, `caloric deficit`.

## Out of scope
Layout/text-scale (batch 5, already committed by the time you start), profile screen and sign-out (batch 6), plan calculation, the nutrition/cardio/AI rebuilds. If something forces a backend change or a product decision, stop and ask.

## Done when
`flutter analyze` 0 issues, `flutter test` green, one commit with the message above, progress row.
