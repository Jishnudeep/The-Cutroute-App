<div align="center">
  <img src="docs/images/icon.png" width="112" height="112" alt="CutRoute app icon">
  <h1>CutRoute</h1>
  <p><strong>Your workouts, food, cardio and weight in one app.</strong></p>
  <p>Built with Flutter, FastAPI, and Supabase.</p>
</div>

<table>
  <tr>
    <td align="center" width="33%"><img src="docs/images/today.png" alt="Today tab with calories and protein left, and the next workout, snack and steps" width="240"><br><sub>Today</sub></td>
    <td align="center" width="33%"><img src="docs/images/workout-logging.png" alt="Logging set 3 of bench press with the rest timer and last week's sets" width="240"><br><sub>Workout logging</sub></td>
    <td align="center" width="33%"><img src="docs/images/recovery.png" alt="Recovery screen with a front and back body map of which muscles are ready" width="240"><br><sub>Recovery</sub></td>
  </tr>
  <tr>
    <td align="center" width="33%"><img src="docs/images/progress-workouts.png" alt="Progress tab, Workouts view, with weekly volume totals and chart" width="240"><br><sub>Progress, Workouts view</sub></td>
    <td align="center" width="33%"><img src="docs/images/progress-lifts.png" alt="Progress tab, Lifts view, listing each lift with its trend" width="240"><br><sub>Progress, Lifts view</sub></td>
    <td align="center" width="33%"><img src="docs/images/nutrition.png" alt="Nutrition tab with calories left, macros and the day's meals" width="240"><br><sub>Nutrition</sub></td>
  </tr>
</table>

These pictures show sample data.

## What it does

Dark theme only. Weights are in kg.

- **Today**
  - Switch between days using the header arrows or the week strip.
  - See daily calories and macros left or eaten against your targets, or a prompt to set targets.
  - View suggested next actions for today (resume or start a workout, weigh in, log a meal, add steps, or open a daily review) alongside items already logged that day.
  - Open the log button to add a meal, weigh-in, workout, cardio session, or step count.

- **Workouts**
  - Create and edit routines from the exercise catalog or add custom exercises.
  - Start or resume a workout, log sets with a rest timer, and see values from the last time you did each exercise.
  - The Graphs button during a workout opens that exercise's graphs.
  - Tap a marked day on the calendar to show that workout. Rate effort from 1 to 10 and keep optional private workout notes visible only to you.

- **Nutrition**
  - Log meals by day with calories, protein, carbs, fat, and optional fiber (breakfast, lunch, snack, dinner, and drinks).
  - Track daily calories and macros against your targets. Cardio calories are added to the calorie budget if that is switched on in Profile (it is off by default).
  - See the daily fiber total when fiber is entered on at least one meal.
  - Repeat recent meals, or estimate calories and macros from a short description, or from a photo with optional added details. Estimates list the web sources they drew on when a search found any.

- **Cardio**
  - Log walking, running, cycling, swimming, or other sessions with intensity, duration, and optional distance in km and calories burned.
  - Enter daily step counts by hand.
  - Review a 7-day summary alongside recent sessions.

- **Progress**
  - Weight view: track weigh-ins over time, see the 7-day average and weekly rate, log new weigh-ins, and jump to AI reviews with the Review my week button.
  - Food view: compare daily averages against your targets, with logged gaps left out of averages.
  - Workouts view: inspect weekly volume, sets, or time, weekly sets per muscle group, a monthly workout calendar, and weekly steps and cardio charts.
  - Lifts view: open any logged exercise to view heaviest weight, volume (or total reps for bodyweight exercises), and recent sets.

- **Profile, recovery, and AI reviews**
  - Profile (opens from the avatar on Today or Workouts): view your signed-in email, edit body details, goal, target weight, and activity level under Change my details, recalculate daily targets, set or remove your daily step goal, toggle whether cardio calories add to your daily budget, and sign out.
  - Recovery (opened from the Recovery card on Workouts): view a recovery estimate across 16 muscle groups on an interactive front-and-back body map, see which muscles are ready, almost ready, or still resting, and start the next routine or resume an active workout.
  - AI reviews (opened from the Progress app bar, the Review my week button on Weight, or Today): request a written review of today's workout, today's meals, or the last 7 days, check how many reviews remain today, read reviews from the last 30 days, and redo a review if needed.

## AI features and privacy

- Meal estimates (photo or text) and AI reviews require `GEMINI_API_KEY` on the backend. When it is blank, neither feature calls an external service and both return a plain message. You can still enter meal numbers by hand.
- Meal photos must be JPEG or PNG, up to 1.5 MB. The backend strips metadata (EXIF, text, comment, and time fields) in memory, sends the image to Google's Gemini service, and does not save it.
- A photo is not sent as soon as you pick it. The meal form shows a preview with an optional "Add details" field (up to 300 characters, for example "cooked in ghee, ate half"). Only that text goes with the photo, and nothing is sent until you press Estimate.
- **How an estimate is made.** Google's Decisions API (`GEMINI_ROUTER_MODEL`) first scores how complex the meal is from 0 to 2. An agent built with Google ADK then reads the photo or description, running on `GEMINI_COMPLEX_MODEL` for scores of 1.4 or more and on `GEMINI_MODEL` otherwise. It asks a second agent (`GEMINI_SEARCH_MODEL`) to look the foods up with Google Search.
- **What happens when a model fails.** Each step moves on when a model is out of requests, slow or failing:
  - Router: the meal is treated as not complex.
  - Main agent: the other estimate model takes over, even halfway through.
  - Search agent: `GEMINI_SEARCH_BACKUP_MODEL` searches instead. If that fails too, the estimate is finished without sources.
  - Everything above, or 25 seconds passing: one direct request without search to `GEMINI_MODEL`, then to `GEMINI_COMPLEX_MODEL`.
  - If all of that fails, the app says estimates aren't available and you can type the numbers in. The backend stops after about 40 seconds, the app after 45, and you can cancel.
- **Sources.** Up to 3 web pages taken from Google's grounding data, most cited first. Links open in your browser. An estimate can have no sources: the fallback was used, or no search result was attached. The numbers are estimates even when sources are listed.
- **Google search suggestions.** Google's [grounding terms](https://ai.google.dev/gemini-api/terms) require its search suggestions to be shown with grounded results, so the Android and iOS apps display them unmodified under the sources, with JavaScript off. The web and desktop builds cannot display them, so they do not list sources. Sources and suggestions are held only while the form is open: they are not saved with the meal, and CutRoute does not track taps on them.
- Meal text, images, search queries, sources and model output are not written to server logs.
- AI reviews send a JSON snapshot of the relevant logs to Google's Gemini service:
  - Daily workout review: date, weekday, routine name, duration, effort rating and label, exercises and completed sets, comparisons to the previous session, totals, and cardio logged that day.
  - Daily meal review: date, weekday, meal names, types, calories, macros, fiber, whether each meal was estimated, totals, goal, and daily targets.
  - Weekly review: 7 days of workout, set, volume, effort, meal, calorie, protein, cardio minute, step, and weight entries, plus totals, day counts, averages, weight change, goal, calorie target, and protein target.
- There are two separate confirmation notices: one before your first photo estimate and one before your first AI review. Each explains that the data goes to Google's Gemini service and that Google may keep it, use it to improve its products, and have people review it. The photo notice also says that Google Search is used. Acceptance is stored securely on the device and cleared on sign out, so both notices show again after signing out. People who accepted the earlier photo notice see the new one once.
- A typed meal description has no confirmation dialog. The meal form shows "Your description, photo and details are sent to Google for the estimate, which uses Google Search." before you submit.
- Private workout notes are never selected or sent to Google. AI review snapshots also leave out your email address, user ID, auth tokens, age, height, and gender.
- Per-user rate limits are counted in server memory per worker process and reset when the server restarts. Defaults are 30 meal estimates per local day, 6 per minute, and 10 AI reviews per local day.
- One estimate counts once against these limits but usually makes several Gemini requests (one to the router, two to the estimating agent and one to the search agent). Google's own quotas apply to the whole project, shared by everyone using the backend.
- With `GEMINI_FREE_TIER` on, the backend counts requests per model and skips one that is full instead of sending a request that would be refused. The counts are kept per server process, so a refusal from Google also makes the backend skip that model until its limit resets. The free-tier limits it uses, from [Google AI Studio](https://aistudio.google.com/rate-limit) in December 2026, are in `backend/services/ai/model_limits.py`:

  | Model | Per minute | Per day |
  |---|---|---|
  | `gemini-helium` | 5 | 20 (about 10 complex meals; often too slow, see below) |
  | `gemini-3.5-flash-lite` | 15 | 500 (shared with AI reviews) |
  | `gemini-2.5-flash-lite` | 10 | 20 |
  | `gemma-4-26b-a4b-it` | 30 | 14,400 (often refused as overloaded) |
  | `gemini-decision-2` | 200 | 10,000 |

- In live checks on 29 December 2026, `gemini-helium` took anywhere from 4 to 52 seconds per request. The main agent waits 9 seconds for a model, so many complex meals are still estimated by `GEMINI_MODEL`.

## Tech stack

- Frontend: Flutter and Dart (Riverpod, GoRouter, Dio, fl_chart, flutter_secure_storage, image_picker, url_launcher, webview_flutter)
- Backend: Python 3.12+, FastAPI, Pydantic Settings, httpx, python-jose, and Google ADK, managed with `uv`
- Database and auth: Supabase (Postgres with Row Level Security and Supabase Auth)
- AI: Google Gemini (optional, for meal estimates and AI reviews)

## Project structure

- `cutroute-ui/`: Flutter app.
- `backend/`: FastAPI backend.
  - `backend/migrations/`: Numbered SQL migrations (`001` to `008`).
  - `backend/tests/`: Pytest suite.
- `index.py`, `vercel.json`, `requirements.txt`, `.vercelignore`: Root Vercel deployment files.

## Getting started

### Prerequisites

- Flutter SDK (Dart comes with it; `cutroute-ui/pubspec.yaml` requires Dart 3.11.4 or newer)
- Python 3.12+
- `uv`
- A Supabase project

### Database

For a new Supabase database, run every file in `backend/migrations/` once, in number order, for example in the Supabase SQL editor. The Supabase CLI `db push` command does not pick up `backend/migrations/`.

The backend gives each new user 60 starter exercises, so there is nothing to seed.

### Backend environment

Copy `backend/.env.example` to `backend/.env`.

Required settings:

- `SUPABASE_URL`: Your Supabase project URL.
- `SUPABASE_KEY`: Your Supabase anon key.
- At least one token verifier: `SUPABASE_JWT_SECRET` or `SUPABASE_JWKS_URL`. The URL has the form `https://<project-ref>.supabase.co/auth/v1/.well-known/jwks.json`, and the example file holds a placeholder for your project reference.

Optional settings in `backend/.env` (defaults from `backend/config.py`):

- `GEMINI_API_KEY`: Blank by default. Enables meal estimates and AI reviews when set.
- `GEMINI_MODEL`: Default `gemini-3.5-flash-lite`.
- `GEMINI_COMPLEX_MODEL`: Default `gemini-helium`. Estimates meals that score as complex, and backs up `GEMINI_MODEL`.
- `GEMINI_ROUTER_MODEL`: Default `gemini-decision-2`. Scores how complex a meal is.
- `GEMINI_SEARCH_MODEL`: Default `gemini-2.5-flash-lite`. Runs Google Search for meal estimates. It must be a `gemini-*` model, because ADK's search tool rejects other names here. Change it only if your key has search quota on the other model.
- `GEMINI_SEARCH_BACKUP_MODEL`: Default `gemma-4-26b-a4b-it`. Searches when `GEMINI_SEARCH_MODEL` can't.
- `GEMINI_FREE_TIER`: Default `true`. Set it to `false` once billing is on, so the free-tier limits no longer apply.
- `ESTIMATE_DAILY_CAP`: Default `30` (minimum `1`). Per-user meal estimates per local day.
- `ESTIMATE_PER_MINUTE`: Default `6` (minimum `1`). Per-user meal estimates per minute.
- `REVIEW_DAILY_CAP`: Default `10` (minimum `1`). Per-user AI reviews per local day.
- `CORS_ALLOW_ORIGINS`: Blank by default. Comma-separated list of extra allowed origins.

### Run the backend

From the repository root:

```bash
uv run --project backend uvicorn backend.main:app --reload
```

### Run the app

From `cutroute-ui/`:

```bash
flutter pub get
flutter run
```

By default, the app calls `http://10.0.2.2:8000`, which points to the host machine from an Android emulator. For any other target, pass `--dart-define=API_BASE_URL=http://<address>:8000`.

For a physical phone on your local network, pass your computer's network address to `API_BASE_URL` and start the backend with `--host 0.0.0.0`:

```bash
uv run --project backend uvicorn backend.main:app --reload --host 0.0.0.0
```

Use an `https` address for release builds.

### Build the app

From `cutroute-ui/`:

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://<address>
```

## Hosting on Vercel

- `index.py` is the entry point Vercel loads.
- `vercel.json` sets the framework to `fastapi`, the region to `bom1` (Mumbai; change it to one near your Supabase database), and a 60 second function time limit.
- The root `requirements.txt` is a copy of `backend/requirements.txt`. Copy it again whenever `backend/requirements.txt` changes.
- `.vercelignore` excludes files the server does not need.

Set the environment variables in Vercel and never commit them. Then build the app with your server's address (see "Build the app").

## Running tests

From the repository root:

```bash
uv run --project backend pytest backend/tests -q
```

From `cutroute-ui/`:

```bash
flutter analyze
flutter test
```

## License

This project is licensed under the [MIT License](LICENSE).
