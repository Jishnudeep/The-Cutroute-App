# CutRoute: whole-product review and first-release design

Date: 2026-10-22
Status: draft for the owner's approval
Scope of this document: review and design only. No product code, tests or dependencies were changed to produce it.
Evidence: PRD (`PRD` in the main checkout), `BACKEND_IMPLEMENTATION_PLAN.md`, all of `backend/` (routers, schemas, services, migrations), `cutroute-ui/lib/` (models, router, theme, screens), the Stitch mockups in `stitch_assets/`, the earlier files in `reviews/`, plus an impeccable UI critique (design review, detector run and a mechanical scan of the Dart code). Working notes are in the shared notes folder (`product-review-recon.md`, `ui-critique-assessment-A.md`, `ui-critique-assessment-B.md`).

## 1. Verdict

The idea makes sense and is worth building. The product is a workout, meal and weight tracker for someone on a cut, with a few AI helpers. Its pieces are mostly well chosen. As a whole it is not yet one product, for four reasons:

1. **The app and the server have never talked.** The Flutter app runs entirely on `MockData`. It has no HTTP, auth or storage code, and there is no sign-in screen. The backend implements 36 of the 43 endpoints in its plan, and the missing 7 are exactly the AI and dashboard ones. The earlier backend review says "READY to wire up to Flutter", but that was measured against its own checklist and not against what the app needs.
2. **The two sides disagree about the data.** Section 7 lists the mismatches. The most important is that the app needs weight, reps and rest time per set, per-exercise history and cardio intensity, and the backend stores none of them in a usable form.
3. **The screens people will use daily are the least finished.** The owner will mostly log workouts and meals. The active-workout screen cannot edit weight or reps. Adding a meal is a dead button. The most polished screen (the dashboard) never shows whether the user is on track for their target weight, which is the point of a cut app.
4. **The dashboard and reviews promise data the product does not collect** (heart rate, sleep quality, "metabolic rate", a daily score). That would cost trust the first time someone notices.

None of this means starting over. The visual identity (dark tonal surfaces, blue for training, sage for nutrition, coral for cardio), the RPE rating screen and the muscle silhouette are the authored parts of the design and should be kept. The work is to finish the logging loop end to end, fix the data model once, and then polish.

## 2. Who it is for, and what success looks like

- **First user: the owner. Then a handful of friends.** This is not a public launch. That keeps account deletion, data export, a light theme, multi-language and store compliance out of the first release, but it does not excuse safety limits on health numbers (section 5, gap 5), because friends will type their own bodies into it.
- **Daily use: logging workouts and meals.** Everything else (weight, cardio, steps, dashboard, recovery) supports those two habits.
- **Success for the first release:** the owner can use it for a full training week instead of a notes app: log every set in the gym with one hand, log every meal in a few taps, log weight, and open the app each morning to see what is left to do today and whether the cut is on track.
- **Anti-goals.** An AI feature that invents numbers. Marketing copy ("elite athlete", "neural analysis"). Metrics the app cannot measure. A first release that depends on the gym having good signal (see section 6, which parks this decision). Telling users to eat below safe limits.

## 3. The core loop and whether the product supports it today

The loop: plan (routines and targets), train (log sets), log (meals, weight, cardio, steps), recover (rating and recovery estimate), see progress (today, route to target weight, per-lift history).

| Step | Screen today | Backend today | Status |
|---|---|---|---|
| Sign up, onboard, get a plan | Welcome, sign-up, 3 onboarding screens, all mock. "Sign In" does nothing. Plan result is never shown (the PRD asks for it). | Auth, profile and `calculate-plan` exist. Shared auth client and no-op sign-out are problems (section 8). | Not wired. |
| Plan: build a routine | "Add" and "Add New Routine" do nothing. | Routine and exercise CRUD exists. Exercise fields differ from the app (section 7). | Not wired. |
| Train: log sets | Layout exists, but weight and reps are read-only text, the clock is a constant, "previous" shows the baseline and the timer starts on screen entry. | Start, log set, finish, previous session exist. No rest time, no duration. | Screen needs rebuilding. |
| Log a meal | Dead buttons. A text field with no submit. Macro bars hardcoded. | CRUD and daily summary exist. No photo or text estimate. No "beverage" type. | Needs building. |
| Log weight | "Update Weight" does nothing. | Log, history, latest exist. No trend or projection. | Needs building. |
| Log cardio and steps | Static decoys, no steps input. | Sessions and steps exist. Cardio has no intensity. | Needs building. |
| Recover | Silhouette and RPE screens are well made, using a second copy of the recovery rules in Dart. | Feedback and recovery endpoints exist. | Mostly built. Needs wiring and one source of truth. |
| See progress | Dashboard with hardcoded numbers. | No dashboard, trend, volume or PR endpoint. | Needs building. |
| AI reviews | Both buttons do nothing. | No endpoints. | Later (section 9). |

## 4. Decisions made with the owner

These came out of the interview and mockups. Each one stands unless the owner changes it.

**D1. Workout logging screen: one set in focus, whole workout one tap away.**
- The main view shows the current exercise, last time's performance, large steppers for weight and reps (prefilled from the last session) and one large "Log set" button within thumb reach.
- A slim rest bar sits above it and starts when a set is logged.
- A strip at the top shows the exercises. After a discussion about long workouts, the strip uses **numbered chips** (a tick when done, the current one highlighted) that scroll sideways and keep the current exercise in view, with the exercise name shown below. The last item opens the full overview list.
- The overview shows every exercise with set progress, lets the user jump to any exercise, and has "Add exercise".
- Close and Finish ask for confirmation and report the real number of sets logged. (Owner's decision: the layout. My call: confirmation behaviour and draft saving, see section 12.)

**D2. Adding a meal: manual always works, a photo pre-fills the same form.**
- Fields: meal type, what was eaten, calories, protein, carbs, fat, optional fiber.
- Meal types: breakfast, lunch, snack, dinner and **beverage** (coffee and soft drinks). Beverages count toward the daily totals.
- "Snap your meal" opens the camera. The estimate fills the form, shows the dishes and a total, and is labelled as an estimate. The user edits any number before saving.
- Calories and macros are both required parts of the design (owner: "calories plus macros are important").

**D3. Home screen: "today first".**
- Calories and macros remaining lead the screen, then the next routine with one tap to start, then a smaller weight-route card with a "Log weight" button.
- Removed: heart rate, the unexplained daily score, the muscle-volume bars.

**D4. Cardio and steps are in the first release as simple logs.** Steps are typed by the user. Reading the phone's step counter is **recorded as a later item**.

**D5. AI reviews are not in the first release, but the first release must carry what they will need** (section 9).

**D6. Muscle recovery stays, labelled as an estimate.** The owner deferred this to me, so it is my call.

**D7. Offline saving in the gym: parked.** The owner asked to decide it later. The design must not rule it out (section 6).

## 5. The five gaps, designed

### Gap 1. Exercise identity and per-exercise progress

**Problem.** Exercises are rows inside a routine, so "Incline DB Press" in two routines has two IDs, and the app cannot show progress for a lift. Deleting an exercise from a routine sets `exercise_id` to NULL on its logged sets, which loses that history. "Previous performance" works only within one routine.

**Design.**
- A per-user `exercises` catalog: id, user id, name, primary muscle group, optional equipment, archived flag. A user's catalog is theirs alone (no shared global list in this release).
- A `routine_exercises` table linking a routine to a catalog exercise with order, target sets, a rep range and a starting weight.
- Logged sets reference the catalog exercise id and also copy the exercise name at logging time, so history survives renames and deletions.
- Typing a name in the routine editor suggests existing catalog entries first, so the same lift is not created twice. Names are compared case- and whitespace-insensitively.
- "Previous performance" on the logging screen comes from the most recent completed session containing that catalog exercise, whatever routine it was in.
- Per-exercise history (new endpoint): per session the top set, estimated one-rep max (Epley), total volume, and a flag for a personal record. This is the PRD's "personal records per exercise".
- The data is empty today, so the schema can change directly. No data migration is needed. (If the owner has already logged anything in a real database, group old exercises by user and lower-cased name to build the catalog.)

### Gap 2. Weight trend and projected route to the target weight

**Problem.** The app is a cut app but only lists weigh-ins. The home screen has no route and the model's `targetWeightKg` is never shown.

**Design.**
- A pure function (unit-tested, no database) turns weigh-ins into: a smoothed trend (exponentially weighted moving average, so a single water-weight spike does not move it much), the weekly rate of change over the last 14 days, and a projected date to reach the target.
- Projection only shows with at least 3 weigh-ins spanning at least 10 days and a rate heading toward the target. Otherwise the card says how many more weigh-ins it needs. It never shows a made-up date.
- Status against plan: the plan's intended rate (section 5, gap 5) versus the actual rate gives "on pace", "behind" or "ahead".
- One endpoint returns the points, trend, rate, projected date and status. The home screen card and a fuller weight screen both use it.
- Logging weight is a bottom sheet with a stepper, from the home card. One entry per day (already enforced; a second entry replaces the first).
- The calorie plan derives the deficit from the intended weekly rate (about 7,700 kcal per kg of fat), not a flat -500 for everyone.

### Gap 3. Meal-logging friction

**Problem.** Calories are typed by hand. The README promises "AI-enabled meal search", but no endpoint exists. The PRD's idea (an agent does a web search) is slow and fragile.

**Design.**
- `POST /api/meals/estimate` takes a photo or a short text ("latte, 300 ml") and returns dishes with calories and macros, a total and a confidence indicator.
- The phone downsizes the photo (about 1024 px on the long side, under 1 MB) before upload. The server does not store the image. It keeps only the text result. (My call, see section 12.)
- The estimate always lands in the editable form. Saving records `source`: `manual`, `photo`, `text` or `repeat`, so later reviews know which numbers are estimates.
- "Add again" on a previous meal and a short recents list make repeat meals (the usual coffee) a two-tap entry. This is part of the friction fix, whether or not a photo is used.
- If the AI call fails or times out, the form stays usable and says so in plain words.
- The estimate endpoint needs a per-user rate limit and a daily cap, because the free tier has request limits and a paid tier would cost money per call. The user is told once, before the first photo, that the photo is sent to Google for analysis.
- Calories and macros are checked against each other on the client: if macros imply a calorie total about 15 percent or more away from the entered calories, show a small hint. This is advisory only.
- Database: add `beverage` to the meal type check, add `source`, and add a time of day (`logged_at`). Meals already carry a client-supplied calendar `date`.

### Gap 4. Timezone-correct day boundaries

**Problem.** `GET /api/workouts/calendar` filters by UTC month bounds and groups by the UTC date part of `start_time`. A workout at 23:30 in UTC+5:30 or at 00:30 in UTC-7 lands on the wrong day. History, weight, cardio and step windows also compute "today" in UTC.

**Design.**
- Store an IANA timezone on the profile (for example `Asia/Kolkata`), set from the device at sign-up and editable.
- Store a `local_date` on each workout session, computed once at start time from the profile timezone (or the device's timezone sent with the request). This keeps old workouts on the day they happened if the user later travels or changes zone.
- Meals, weight, cardio and steps already take a client `date`; keep that. Every "last N days" or "this week" window is computed from the user's local today, not from UTC.
- The calendar endpoint groups by `local_date`.
- Midnight rule (my call): an item belongs to the calendar day on the clock when it was logged. There is no "late night counts as yesterday" shift in this release.
- Test with at least one half-hour-offset zone (UTC+5:30), one negative zone, and a daylight-saving change.

### Gap 5. Input bounds and safety

**Problem.** Only `rpe` has a range check. Age, height, weight, calories, macros, steps, reps and durations accept any number, including negative or absurd ones. `calorie_calculator.py` has no lower limit and always subtracts 500 for `lose_fat` and `lose_weight` whatever the target. `calculate-plan` treats a value of 0 as missing.

**Design.** Enforce limits in three places: the Flutter form (so users get an instant, kind message), Pydantic (a clear 422), and database `CHECK` constraints (so no path can bypass them). Proposed limits (my call, marked for adjustment):

| Field | Allowed range |
|---|---|
| Age | 18 to 100. The app is for adults. |
| Height | 120 to 230 cm |
| Body weight, target weight | 35 to 300 kg |
| Meal calories | 0 to 5,000 per entry. Macros 0 to 1,000 g each. |
| Steps | 0 to 100,000 per day |
| Cardio duration | 1 to 600 minutes |
| Reps | 0 to 100 per set. Set weight 0 to 1,000 kg. Sets per exercise up to 20. |
| RPE | 1 to 10 (already enforced) |
| Names and notes | 1 to 100 characters, and 2,000 for notes |
| Meal type, cardio type, intensity, gender, goal, activity level | closed lists that match between the app, Pydantic and the database |

Plan safety rules:
- Daily calorie floor of 1,500 (male) or 1,200 (female), applied after the deficit. If the floor changes the plan, the plan screen says so.
- The weekly weight-loss rate is capped at the smaller of 1 kg and 1 percent of body weight, and the goal screen offers rates up to that cap (for example 0.25, 0.5 and 0.75 kg per week).
- A target weight that would give a BMI below 18.5 is refused with an explanation.
- A target at or above the current weight combined with a "lose" goal is refused.
- Protein is computed from body weight (about 2 g/kg), and carbs are floored at zero so a high-weight, low-calorie plan cannot produce negative carbs.
- The onboarding "plan" screen shows maintenance calories, the daily target and the protein, carb and fat targets, as the PRD requires. A short line says the numbers are estimates, not medical advice.
- Fix the zero-treated-as-missing check by comparing against `None`.

## 6. Other gaps

- **Offline use in the gym (decision parked; release 1 defaults to online-only, section 12).** Gym signal is often poor, and losing a set is the failure a user would notice most. The decision is the owner's, later. To keep the door open: give every set, meal and workout a client-generated UUID so a retried upload cannot create duplicates, make the create calls idempotent, and keep the in-progress workout state in one place in the app (not scattered across screens) so a local copy can be added.
- **Units (decision made by default).** Store and send kilograms and centimetres. Show kg only in the first release. Pounds, plate-based steppers and foot/inch height are later.
- **Steps and health platforms.** Typed steps first. Reading the phone's step counter (Android Health Connect, and the iOS equivalent) is a later item. It needs a permission flow and platform-specific code. Do not log heart rate or sleep until something actually collects them.
- **Account deletion and data export.** Not needed for a few friends, but needed before any public release. Deleting an auth user needs the server-side service key, which must never ship in the app. Plan for an owner-run script now and an in-app option later. Because meal photos are not stored, there is less to delete.
- **Muscle-recovery credibility.** The model is a fixed table of hours per muscle, scaled by one effort number. It ignores sleep, food, age, the number of sets and the user's own response, so it should read as a rough guide ("estimate" label, soft wording, never a medical or injury claim). Two things should change: there is one rule set, in the backend, and the app reads it (today it is duplicated in Dart); and the recovery clock should start from the session end time, not from when feedback is submitted. Also the muscle list a user can pick must match the list the backend knows, or the unknown muscle is silently stored but never shown.
- **Skipping feedback.** The PRD says the feedback modal can be skipped. Today the session is only completed by the feedback call, so a skip leaves a session open. Finishing a workout must complete the session by itself, and feedback becomes an optional second step. A skipped rating means no recovery update. Submitting feedback twice must be refused (add a unique constraint per session).
- **Setup facts that block real use.** No `.env` exists. The Supabase project has not been verified (the account shows a paused "Jishnudeep's Project" and an unrelated active project). The dependency `supabase` was bumped to 2.16.0 because 2.4.5 failed to import, and the code has never been run against it.
- **Documentation drift.** The README says Python 3.9+ and Claude, the project uses 3.12+ and `config.py` holds a Gemini key, and the plan says Anthropic. The owner chose Gemini (section 11), so change the README and plan to match, and state Python 3.12+.

## 7. Built versus mock, and where the two sides disagree

| Area | Flutter today | Backend today | Decision |
|---|---|---|---|
| Exercise fields | `sets`, `repsPerSet`, `baselineWeightKg`, `muscleGroup` | `target_sets`, `target_reps_min/max`, no starting weight, free-text `muscle_group` | Use `routine_exercises` (gap 1) with a rep range and starting weight. Use `target_sets` and snake_case on the wire. |
| Muscle names | "Rear Delts" (display text) | `rear_delts` | One closed list of keys. The app maps keys to display labels. |
| Set fields | `repsCompleted`, `weightLiftedKg`, `restTimeSeconds` | `reps`, `weight_kg`, `completed`, no rest time | Add `rest_seconds`, `logged_at`. Keep `reps` and `weight_kg` on the wire. |
| Session | start, end, duration minutes | start, end, status, no duration | Derive duration. Add `local_date` and `draft` handling. |
| Cardio | `activityType`, `intensity` (low/moderate/high), calories | `type` (free text), `distance_km`, no intensity | Add `activity_type` as a closed list and `intensity`. Keep calories and distance optional. |
| Meal type | breakfast, snack, lunch, dinner | same four | Add `beverage`. |
| AI reviews | `daily_workout`, `daily_meal`, `weekly` | table check allows `workout`, `meal`, `weekly`. Column is `content`, the PRD says `review_text`. | Align to the PRD's names now (section 9). |
| Recovery rules | Own copy in `workout_feedback_screen.dart` | `recovery_service.py` | Backend only. |
| User and profile | `User` model uses `userId`, `createdAt` | `profiles` use `id` | Decide wire names once in the API contract and generate or hand-write the Dart models from it. |
| Auth | none | Supabase Auth through FastAPI | Add Supabase sign-in screen flow, secure token storage, refresh, and a route guard. |

The first piece of work in any build plan should be a written API contract (names, types, closed lists, ranges) that both sides are built to, because most of the rows above are naming drift.

## 8. Backend defects that matter for the first release

These are findings, not fixes done.
- `database.py` shares one anonymous Supabase client across all requests for sign-up, sign-in and refresh. Auth state set on that client by one user's session can bleed into another's. Use a fresh client per auth call.
- `sign_out` runs on a per-request client built from a header token, so it does not revoke the refresh token the app holds. Treat sign-out as a client-side token delete plus a server revoke by user.
- JWT verification is hard-coded to HS256 with a shared secret. Newer Supabase projects sign with asymmetric keys, so verification must fetch the project's public keys, or the app must be checked against the actual project settings.
- Sign-up returns 400 when the project requires email confirmation (no session comes back). Decide how friends sign up (confirmation on or off) and handle it in the app.
- Feedback and recovery use "now" instead of the session end time and trust a muscle list sent by the client. Derive affected muscles from the sets actually logged, with the client's list as a display preview.
- The calendar and every `days=N` window use UTC (gap 4).
- Create and update endpoints reuse the create schema for updates, which blocks partial updates and invents required fields. Use separate update schemas.
- Deleting a meal or cardio session reports success even if nothing matched.
- There are no tests. A scratch test file mentioned in the older review is not in the repository.

## 9. Built to carry the AI reviews later

The reviews are out of the first release. The first release must capture, from day one:
- Per exercise: catalog id, name, sets with weight, reps, rest time and completion time (gap 1).
- Per session: start, end, local date, the effort rating and the descriptor, and the private note. The private note is stored for the user only and is never part of any review input.
- Per meal: type, time of day, calories, protein, carbs, fat, fiber, and `source` (manual, photo, text, repeat).
- Weight, steps and cardio, each with a local date.
- Days in the user's timezone (gap 4).
- The `ai_reviews` table with the PRD's names: `review_type` of `daily_workout`, `daily_meal` or `weekly`, `date`, `input_snapshot` (JSON) and `review_text`, plus optional `scores`.
- One backend AI module with the provider behind it. The photo estimate is its first caller, and reviews are the second. The module owns the prompt, the response shape, rate limits and logging, and never logs images.
- Truthful reviews: when a day has no data, the review says so (the PRD's fallback), and it never invents sleep, heart rate or metabolic numbers.
- The weekly "Sunday morning" trigger needs a scheduler and notifications, which are separate work from the review text itself.

## 10. UI design review and a better design

### Findings

An impeccable critique gave the current UI 16 out of 40 on Nielsen's heuristics (the "Poor" band). Most of that is prototype state, not bad taste. The detector part was run against the Stitch HTML mockups because it does not read Dart. The mechanical scan covers the Dart sources.

What works and should be kept:
- The tonal dark surfaces and the category colors (blue, sage, coral).
- The RPE screen, with a big numeral, a color ladder and plain-language descriptors.
- The muscle silhouette with a text Breakdown fallback.
- The ruler weight picker (but add manual entry).

Priority issues:
- **P0, logging a set is not possible.** Weight and reps are read-only (`active_workout_screen.dart:229-243`), the set check is 32 dp, the rest timer starts when the screen opens, the routine is always `routines[0]`, and nothing persists. Addressed by D1.
- **P1, the home screen does not answer "am I on track?"** It shows a heart rate that is not in the PRD, an unexplained 88 percent score, an unlabeled bar chart, and a dead "Update Weight". Addressed by D3 and gap 2.
- **P1, invented data and marketing copy.** Sleep quality, metabolic rate, "Trusted by 2,000+ athletes", a 9.2 out of 10 score, "neural analysis", "Obsidian Engine", "atelier". Delete them. The weekly card follows the PRD's structure: what went well, what fell short, one recommendation.
- **P1, finishing and abandoning are unsafe.** Close discards with no prompt, Finish sends hardcoded values (7 of 7 sets), skipping feedback drops the session.
- **P1, below the quality floor on contrast and text.** Measured values: white text on the primary blue (`#3291FF`) is 3.17:1, and 1.7:1 at the light end of the gradient. Input hints are about 1.3:1. The `outlineVariant` color is 1.99:1 on the background. The nav text is about 4.2:1 at 10 sp. Dozens of labels are 8 to 10 px: 56 font-size literals are under 12 px. Only 7 `Semantics` calls exist in the whole app, and there is no text-scale handling.
- **P2, repeated decoration.** Gradient headline text, an eyebrow pill, a 4 px colored side stripe on review cards, about 16 glow shadows, 11 gradients, a third typeface (Fraunces) that the design system does not declare, and an all-caps tracked label above nearly every section.
- **P2, wiring bugs.** `TextEditingController` is created inside `build` in the nutrition and cardio screens, so typed text is lost on rebuild. Macro bars are fixed at 80 percent. A hardcoded 2,200 replaces the user's calorie target. 16 buttons do nothing. Several avatar image URLs are fake and fall back silently.
- **Mockup problems.** Some are in the mockups themselves (the heart rate, the invented stats, white text on blue), so rebuilding the app to match them would copy the problems.

### The better design (direction, with the agreed screens)

- **Keep the identity, lose the noise.** Same palette and category colors. One type family. A minimum text size of 12 sp for anything someone must read, and 11 sp only for non-essential captions. Drop the gradient headline, the eyebrow pill and the side stripes. No glows.
- **Make the three daily screens the best ones**: the logging screen (D1), the add-meal flow (D2), and the home screen (D3). All primary actions sit in the bottom half of the screen, with 48 dp minimum targets (56 dp for "Log set").
- **Honest content.** Every number on a screen comes from the user's data or a labelled estimate. Every empty state says what to do next. Every async action has a loading and an error state.
- **Design tokens first.** Before rebuilding screens: a type scale (about 12, 14, 16, 18, 24, 32, 40), a spacing and radius scale, semantic colors (warning, success, recovery levels, "on gradient") and a hint color that passes 4.5:1. Replace the 29 raw `Color(0x...)` values with tokens.
- **Shared components**, extracted once and reused: app bar (7 copies today), a number stepper field, a choice tile or segmented control, a stat tile, an empty state, a bottom sheet, a progress bar, a solid button variant, and one scaffold that handles the bottom-nav padding.
- **Accessibility**: labels on every icon button, `Semantics` on custom controls (the ruler, the silhouette, the set check), color never the only signal (status chips already have text), and the layout must reflow at larger text sizes instead of shrinking text with `FittedBox`.
- **Copy**: plain gym language. "Review", "Meals", "Cardio", not "Intelligence" or "Velocity". "Rating of perceived exertion", not "Rate of".
- **Navigation and onboarding**: a working Sign In; one consistent step count in onboarding (today it says 1 of 3, 2 of 4 and 3 of 4); the plan reveal after onboarding; a clear "Tracking only" path that skips targets and says what is hidden because of it.
- **Phone only.** Remove the desktop and tablet branches in the welcome screen. Remove remote image URLs, or bundle any imagery in the app.
- **Light theme**: not in the first release. The dark-only choice is worth revisiting for kitchen daylight, and logging screens should keep a high-contrast text option.

## 11. Decisions the owner made after the interview, and what is still open

**Decided by the owner.**
1. **The backend is deployed to a hosting service**, not run from a laptop. The build plan therefore needs a deployment workstream: a host that runs the FastAPI app behind HTTPS, secrets kept in the host's settings (never in the repository or the app), a per-build base URL in the app, CORS reviewed for the real origins (a native app needs none, so the localhost list is only for local development), and a health check. Choosing the host is left to the builder; pick one with a free or low-cost tier, and note that free tiers may sleep an idle server, which makes the first request slow. The Supabase service key never goes on the phone.
2. **AI provider: Google Gemini, free tier.** The README and plan, which say Claude, must be changed to match `config.py`. Consequences to plan for:
   - Free-tier request limits are low and can change. Check the current limits for the chosen model when building, and size the per-user daily cap under them (my default: 30 estimates per user per day, adjustable). When the limit is hit, the form stays usable and says the estimate is unavailable for now.
   - Free-tier terms may allow the provider to use submitted content to improve its products. Meal photos are the user's own, so tell users once, in plain words, before the first photo estimate that the photo is sent to Google for analysis. Check the current terms when building, and move to a paid tier if that wording is not acceptable.
   - Keep the estimate behind a provider-neutral interface anyway, so a model change is a one-file change. The structured response (dishes, calories, protein, carbs, fat) should be enforced with the provider's schema-constrained output and then validated against the bounds in gap 5. A failed validation is treated like an unavailable estimate.
3. **Supabase project: `ryycjqqfralolbshuaru` ("Jishnudeep's Project", region ap-northeast-2, Seoul), shared with the owner's other apps.** The owner chose to keep using it rather than create a dedicated one, knowing the cautions below. The service key and JWT secret go in the host's settings and a local `.env`, not in chat or the repository. The builder reads the project's JWT signing type from its settings and makes verification match. That part is not a decision.

   **State of the project when checked (2026-10-22, read-only):** status active. It holds CutRoute's 12 tables from migrations 001 to 005 plus a later migration named `init_schema` that is not in this repository. All of them have row-level security on and are empty, and they have the old shapes, so the new design changes them. **Only these CutRoute tables are in scope for this project (owner's statement).** The project also holds tables that belong to other work (`journl_*`, `workout_exercises`, `claims`, `results`, `bias_ratings`, `eval_runs`). They are out of scope: this design does not read, change or depend on them. The project had previously been paused.

   **Cautions for working in a shared project** (the builder must treat each as a requirement):
   - **Known, out of scope: four other tables have row-level security off.** `claims`, `results`, `bias_ratings` and `eval_runs` are readable and writable by anyone holding the project's public key, and that key ships inside the app on friends' phones. The owner has said these tables are not part of this project, so this design does not touch them and does not make fixing them a condition of the first release. It is recorded here so the owner knows that distributing the app also distributes a key that opens them. The fix, when the owner wants it, is `ALTER TABLE "public"."<table>" ENABLE ROW LEVEL SECURITY;` for each. That blocks all public-key access to them, which may break whatever uses them.
   - **The profile trigger would run for every app's sign-ups.** All apps share one set of auth users. The `handle_new_user` trigger on `auth.users` creates a CutRoute profile for any new user in the project, including someone who signs up for the journal app. Replace it: create the profile from the CutRoute backend the first time a signed-in user opens CutRoute (an upsert on first load). Remove the trigger from the project, if it exists, so other apps' sign-ups do not create CutRoute rows.
   - **Never modify objects that are not CutRoute's.** CutRoute migrations only create or alter CutRoute's own 12 tables and their functions, policies and triggers. Before changing a generically named table (`profiles`, `exercises`, `routines`), confirm it is CutRoute's. The builder chooses the namespacing (a dedicated `cutroute` schema is the cleanest, and supabase-py can target a schema when it is exposed in the API settings; prefixed names such as `cr_` are the alternative).
   - **The database and the repository disagree.** The `init_schema` migration (2026-06-02) is not in `backend/migrations/`. Before running anything, diff the live schema against the repository and write new migrations as changes from what is deployed. Do not re-run `001` to `005`.
   - **Auth settings are project-wide.** Email confirmation, password rules, redirect URLs and the JWT secret apply to every app in the project. Turning email confirmation off for CutRoute (section 12) changes sign-up for the other apps too. Check which of them depend on it before changing it, or keep it on and build the confirmation path in the app.
   - **One leaked secret affects every app.** The service key and JWT secret are shared. Keep them only in the host's settings and a git-ignored `.env`.
   - **The free tier pauses idle projects, and this one was paused before.** A paused project takes CutRoute offline for everyone, so plan a keep-alive or a paid plan, and tell friends what to expect.
   - **Tests must not touch shared data.** Row-level-security tests and the end-to-end slice use throwaway test users and CutRoute tables only, and clean up after themselves.
4. **Platforms: Android and iOS are both targets.** Flutter supports both. Notes for the plan: the development machine is Windows, and an iOS build needs a Mac or a cloud build service, plus an Apple developer account to put it on friends' iPhones (TestFlight). Android builds can be shared as an installable file. My call: build and test on Android first, keep every feature platform-neutral, and add iOS builds as soon as a Mac or cloud build and the Apple account are available. If the owner needs iOS on day one, that is a prerequisite to arrange early, because it can take days. Later reading of phone step data needs separate Android and iOS code (section 6).

**Still open.** Nothing blocks planning. The project's keys reach the builder through the host's settings and a git-ignored `.env`, not through chat.

**Defaults I chose where a decision was open**, which the owner can override (section 12): offline saving (build online-only with the cheap mitigations in section 6, unless the owner decides otherwise before the logging screen is built), and email confirmation (off for the small friends group).

## 12. Calls made by me (not the owner), so they can be checked

- Muscle recovery stays as a labelled estimate. (Deferred to me.)
- Numbered-chip exercise strip, and the overview opens from a list icon at the end of it.
- Close and Finish both confirm, the confirm names the real number of sets logged, and a half-finished workout is kept as a draft that can be resumed.
- Photos are analysed and not stored. Only the text result is kept.
- Text estimates (typing "latte") use the same AI call as photos.
- "Next up" on the home screen is the routine after the one done last.
- Cardio calories are shown separately and do not raise the daily food allowance.
- All the numeric limits and the calorie floor in gap 5, the 18+ age limit, and the weekly-rate cap.
- Kilograms only for now.
- A day belongs to the calendar date on the clock when it is logged.
- A derived projection date needs 3 or more weigh-ins over 10 or more days.
- Typed names are matched to the existing exercise list ignoring case and whitespace.
- **Starter exercises.** A new user starts with a bundled list of about 60 common lifts (name and muscle group), copied into their own catalog on first use. Muscle group is required in the routine editor and is chosen from the closed list of keys, because the recovery estimate depends on it. Writing the list is a content task for the builder.
- **"Tracking only" users** get no calorie or macro targets. The home screen shows what they have eaten today instead of "remaining", the meal summary returns targets as null, and the weight card shows the trend and weekly pace without a projected date unless the user later sets a target weight. Users who pick a goal get everything.
- **Offline.** Release 1 is online-only with the mitigations in section 6 (client-generated IDs, idempotent creates, one owner of the in-progress workout state). If the owner decides on offline saving, that decision has to come before the logging screen is built, because it then needs a local store and a sync queue from the start.
- **Email confirmation** is off for the small friends group, and the sign-up screen handles both cases so it can be turned on later. Because the Supabase project is shared (section 11), this is a project-wide setting. Check the other apps before turning it off, and keep it on if any of them depend on it.
- **Android first, iOS as soon as the build route exists** (section 11, item 4), even though the owner wants both.
- **Free-tier privacy notice** before the first photo estimate (section 11, item 2).

## 13. First-release scope ("basic functionality")

**In the first release.** The user can do all of this, on their own phone, against a real backend, and see it again after signing in on another device:
1. Sign up, sign in, sign out, stay signed in. Onboard with profile and goal, and see the calculated plan.
2. Build routines from the exercise list. Start a workout and log sets with editable weight and reps, see last time's numbers, use the rest timer, finish with confirmation, and rate the effort (optional).
3. See the workout calendar by local day, and the recovery estimate.
4. Per-exercise history: last time and personal records.
5. Add meals (manual, photo or text estimate), with calories and macros and the five types. See daily calories and macros against targets. Repeat a past meal.
6. Log weight and see the route card (trend, pace, projected date once there is enough data).
7. Log cardio sessions and daily steps (typed).
8. The home screen from D3.
9. The data model and API contract in sections 5 and 7, with the safety limits.
10. The UI fixes in section 10 that touch these screens: tokens, 48 dp targets, contrast, text floor, honest copy, no dead buttons on in-scope screens.

**Later, in this order.**
1. Offline saving and sync (decision parked).
2. AI reviews: daily workout, daily meal, weekly with the Sunday trigger (section 9).
3. Reading steps from the phone's step counter.
4. Pounds and other units.
5. Account deletion and export in the app. Needed before any public release.
6. Light theme. A dashboard of the other PRD analytics (volume per muscle, workout frequency, rest and duration trends, week-on-week comparison, protein consistency, meal timing).
7. Push notifications, scheduling, sharing.

**Not planned.** Heart rate and sleep tracking. A social feed. Web search for meal lookups (replaced by the photo and text estimate).

## 14. Prioritised recommendations

- **P0 (before anything else).** Write the API contract (section 7) and fix the data model: exercise catalog, set fields, cardio intensity, beverage, timezone and local date, closed lists, bounds. Diff the shared Supabase project (`ryycjqqfralolbshuaru`) against `backend/migrations/`, apply changes as new migrations that touch only CutRoute's objects, replace the sign-up trigger with a first-load profile upsert, change only CutRoute's 12 tables and leave everything else in the project alone (section 11), set up the hosted deployment, and change the README and plan to say Gemini.
- **P0.** Fix the auth defects: per-call auth client, real sign-out, JWT verification matching the actual project, the email confirmation path. Add the sign-in flow and token storage to the app.
- **P0.** Build one real slice end to end: sign in, create a routine, run the new logging screen, persist, and see it again. The old plan called this the "real end-to-end slice". It is the proof that the app and the server agree.
- **P1.** Meals with macros and the photo estimate (with its rate limit), the weight trend and route, cardio and steps, and the home screen.
- **P1.** Design tokens and shared components, then the contrast, size, target and copy fixes on every in-scope screen.
- **P1.** Safe finishing of workouts: confirmation, drafts, completion independent of feedback.
- **P2.** Recovery rules in one place, derived from logged sets and session end time, with the "estimate" label.
- **P2.** Remove invented metrics, remote images and decorative effects from the screens that are not otherwise being rebuilt yet.
- **P3.** Documentation cleanup, desktop branches, undeclared fonts.

## 15. What a later test plan can be built from

This section is the input for the test-suite plan the owner first asked for. It is a description, not a test plan.

**Acceptance flows** (each becomes one end-to-end check): new user signs up and sees a plan; user builds a routine, runs a workout with edited weight and reps, finishes, and sees it on the calendar and in "last time"; user logs a meal manually and from a photo, edits the estimate, and sees remaining calories and macros change; user logs weight over a few days and sees a trend and projected date; user logs cardio and steps; user signs in on a second device and sees the same data.

**Pure functions that deserve unit tests** (no database): the calorie and macro plan with the floor and rate cap; the weight trend, rate and projection (including too-little-data); recovery hours and percent; day-boundary and local-date conversion (UTC+5:30, a negative zone, daylight saving); calories-versus-macros mismatch; per-exercise personal record and one-rep-max estimate; every bound in the table in gap 5.

**Backend tests against a fake Supabase client**: each router, including 401 without a token, one user cannot read another's rows (with the real Row Level Security checked once against a dev project, because a fake client cannot prove it), idempotent creates, partial updates, a meal photo upload with a stubbed AI call, and duplicate feedback refused.

**Flutter tests (light)**: model parsing against the contract, the logging screen (edit weight and reps, log a set, rest timer starts), the add-meal form (photo estimate fills then edits), and a golden or widget check at a large text scale.

**One real slice**: against a development Supabase project, run the first acceptance flow by hand once, then script it. Run it once against the hosted deployment too, from a real phone, because the hosting setup (HTTPS, secrets, base URL, a sleeping free-tier server) is part of what can break.
