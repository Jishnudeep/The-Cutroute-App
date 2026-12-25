# CutRoute

CutRoute is a fitness and nutrition tracking app built with Flutter and FastAPI.

## What the app does

- **Home**: Shows your saved current weight and target weight (or a link to add your details) and how many days you trained this month.
- **Workouts**: Build and edit routines from the exercise catalog or add custom exercises, start or resume a workout, log sets with a rest timer and past-session comparison, view lift graphs (heaviest weight, volume, and recent sets), open past workouts from the monthly calendar (private notes are shown only to their owner), rate workout effort (1 to 10) with optional private notes, and open **Recovery** to see a recovery estimate across 16 muscle groups on an interactive front-and-back body map, which muscles are ready or still recovering, and a button to start the next routine or resume an open workout.
- **Nutrition**: Log meals by day (with optional fiber), track daily calories, protein, carbs, and fat against your daily targets (when set), see the day's fiber total when entered on at least one meal, repeat recent meals, and optionally estimate calories and macros from a photo or short description.
- **Cardio**: Log cardio sessions (walking, running, cycling, swimming, or other; intensity, duration, optional distance and calories burned), type daily steps by hand, and view a 7-day summary alongside recent sessions.
- **Progress**: See your weight trend and log weigh-ins, food averages against your targets, weekly workout volume/sets/time and muscle sets alongside a monthly calendar and steps/cardio charts, and lift graphs. Open **AI Reviews** from Progress's app bar or the **Review my week** button on the Weight view.
- **AI Reviews**: Reached from Progress (not a tab). Ask by hand for a written review of today's workout, today's meals, or the last 7 days (see how many reviews remain today before asking; up to 10 per day by default with no automatic schedule), read reviews from the last 30 days, and redo a review if needed.
- **Profile, Your details, and Daily targets**: View your signed-in email, open **Your details** to edit body details, goal, target weight, and activity level, view or recalculate daily calorie and macro targets under **Daily targets**, edit or remove your daily step goal, and sign out.

## AI features and privacy

- Meal estimates (photo or text) and AI reviews require `GEMINI_API_KEY` on the backend. Leaving `GEMINI_API_KEY` blank disables both cleanly.
- When you ask for a photo meal estimate or an AI review, CutRoute sends the meal photo or your logged data for that day or week (workouts, meals, cardio, steps, weight, goal, and daily targets) to Google's Gemini service after you confirm a one-time notice. Those notices come back after signing out.
- A typed meal description has no notice to confirm: the meal form only says "Your description is sent to Google for the estimate."
- Private workout notes (`private_note`) are never sent to Google.

## Tech Stack

- **Frontend**: Flutter / Dart
- **Backend**: Python 3.12+ / FastAPI / Supabase (managed with `uv`)

## Project Structure

- `cutroute-ui/`: Flutter mobile application.
- `backend/`: FastAPI and Supabase backend API.
- `docs/`: Specifications, plans, deployment notes, and progress log.

## Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) and [Dart SDK](https://dart.dev/get-started) (3.11+)
- [Python 3.12+](https://www.python.org/downloads/) and [`uv`](https://docs.astral.sh/uv/)

### Backend Environment

Copy `backend/.env.example` to `backend/.env` and set your Supabase credentials (`SUPABASE_URL`, `SUPABASE_KEY`, and at least one of `SUPABASE_JWT_SECRET` or `SUPABASE_JWKS_URL`).

Optional backend settings in `backend/.env`:

- `GEMINI_API_KEY`: Enables meal estimates and AI reviews (sent to Google Gemini).
- `GEMINI_MODEL`: Gemini model name (default `gemini-3.5-flash-lite`).
- `ESTIMATE_DAILY_CAP`: Per-user meal estimate limit per local day (default `30`).
- `ESTIMATE_PER_MINUTE`: Per-user meal estimate limit per minute (default `6`).
- `REVIEW_DAILY_CAP`: Per-user AI review limit per local day (default `10`).
- `CORS_ALLOW_ORIGINS`: Comma-separated list of extra allowed origins.

### Running the Backend

From the repository root:

```bash
uv run --project backend uvicorn backend.main:app --reload
```

### Hosting the Backend

The backend runs on Vercel in Mumbai (`bom1`), close to its users. The Supabase database is in Seoul (`ap-northeast-2`).

- `index.py`: the entry point Vercel loads.
- `vercel.json`: the region and time limit.
- `requirements.txt`: a copy of `backend/requirements.txt`. Copy it again whenever that file changes.
- `.vercelignore`: leaves out the Flutter app, docs and tests.

Set the variables from `backend/.env.example` in the Vercel project settings. Never commit them. Build the app with the server's address: `flutter build apk --release --dart-define=API_BASE_URL=https://<address>`.

### Running the Flutter App

From `cutroute-ui/`:

```bash
flutter pub get
flutter run
```

### Running Tests

From the repository root (backend tests):

```bash
uv run --project backend pytest backend/tests -q
```

From `cutroute-ui/` (static analysis and Flutter tests):

```bash
flutter analyze
flutter test
```

## License

This project is licensed under the MIT License.
