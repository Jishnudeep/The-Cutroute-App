# CutRoute Backend Implementation Plan

## Context

CutRoute is a fitness tracking app with a Flutter frontend and Python FastAPI + Supabase backend. The PRD defines 10 database tables, 10 UI screens (welcome, sign-up, 3-step onboarding, dashboard, workouts, nutrition, cardio, AI reviews), and AI-powered features (workout/meal reviews, weekly review, AI meal search). This plan defines the complete backend architecture: database schema, API endpoints, project structure, AI integration, and implementation sequence.

---

## 1. Database Schema — 12 Tables

Uses Supabase Auth for authentication. A `profiles` table replaces the PRD's `users` table, linked to `auth.users(id)`. All PKs are UUIDs. RLS enabled on every table. `updated_at` auto-managed via triggers.

| # | Table | Purpose | Key Enhancements Over PRD |
|---|-------|---------|--------------------------|
| 1 | **profiles** | User data + onboarding + targets | Linked to `auth.users(id)`, adds `daily_protein/carbs/fat_target_g`, `step_goal`, `onboarding_completed`, `avatar_url`, `athlete` activity level |
| 2 | **body_weight_log** | Daily weight entries | `UNIQUE(user_id, date)` — one entry per day |
| 3 | **routines** | Workout routine definitions | Adds `is_archived` for soft delete |
| 4 | **exercises** | Exercises within routines | Adds `sort_order` for UI ordering |
| 5 | **workout_sessions** | Active/completed workout sessions | Adds `status` (in_progress/completed/cancelled) |
| 6 | **workout_sets_logged** | Individual set logs during a session | Same as PRD |
| 7 | **meals** | Meal entries with macros | Same as PRD |
| 8 | **cardio_sessions** | Cardio activity logs | Same as PRD |
| 9 | **steps** | Daily step count | `UNIQUE(user_id, date)` — upserted |
| 10 | **ai_reviews** | AI-generated reviews | Adds `scores` (jsonb) for weekly performance metrics |
| 11 | **workout_feedback** | Perceived exertion (RPE) feedback | Multiplier clocks derived from RPE score |
| 12 | **muscle_recovery_state** | Computed muscle recovery metrics | Stores base, effective hours, and recovery timeline |

### Key Schema Details

```sql
-- profiles (linked to auth.users, NOT custom auth)
CREATE TABLE profiles (
  id            uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email         text NOT NULL,
  name          text,
  avatar_url    text,
  gender        text CHECK (gender IN ('male', 'female')),
  age           integer,
  height_cm     numeric(5,1),
  weight_kg     numeric(5,1),
  goal_type     text CHECK (goal_type IN ('tracking_only', 'goal_oriented')),
  target_weight_kg    numeric(5,1),
  goal          text CHECK (goal IN ('lose_fat', 'lose_weight', 'hypertrophy', 'maintenance')),
  activity_level      text CHECK (activity_level IN ('sedentary', 'lightly_active', 'moderately_active', 'very_active', 'athlete')),
  maintenance_calories integer,
  daily_calorie_target integer,
  daily_protein_target_g integer,
  daily_carbs_target_g   integer,
  daily_fat_target_g     integer,
  step_goal       integer DEFAULT 10000,
  onboarding_completed boolean DEFAULT false,
  created_at    timestamptz DEFAULT now(),
  updated_at    timestamptz DEFAULT now()
);

-- Auto-create profile on Supabase Auth signup
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (id, email) VALUES (NEW.id, NEW.email);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();
```

### RLS Pattern (all tables)
```sql
ALTER TABLE <table> ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can CRUD own rows" ON <table>
  FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());
-- profiles uses: id = auth.uid()
```

### Indexes
```sql
CREATE INDEX idx_body_weight_log_user_date ON body_weight_log(user_id, date);
CREATE INDEX idx_workout_sessions_user_date ON workout_sessions(user_id, start_time);
CREATE INDEX idx_meals_user_date ON meals(user_id, date);
CREATE INDEX idx_cardio_sessions_user_date ON cardio_sessions(user_id, date);
CREATE INDEX idx_steps_user_date ON steps(user_id, date);
CREATE INDEX idx_ai_reviews_user_type ON ai_reviews(user_id, review_type, date);
CREATE INDEX idx_exercises_routine ON exercises(routine_id);
CREATE INDEX idx_workout_sets_session ON workout_sets_logged(session_id);
```

---

## 2. API Endpoints — 38 Endpoints Across 8 Modules

### Auth (4 endpoints)
| Method | Path | Description |
|--------|------|-------------|
| POST | `/api/auth/signup` | Register (email, password) → Supabase Auth → returns tokens |
| POST | `/api/auth/signin` | Login → returns tokens |
| POST | `/api/auth/refresh` | Refresh expired token |
| POST | `/api/auth/signout` | Sign out |

### Profiles (3 endpoints)
| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/profiles/me` | Get current user profile |
| PUT | `/api/profiles/me` | Update profile (onboarding steps + later edits) |
| POST | `/api/profiles/me/calculate-plan` | Compute BMR/TDEE → set calorie + macro targets |

### Weight (3 endpoints)
| Method | Path | Description |
|--------|------|-------------|
| POST | `/api/weight` | Log weight for a date |
| GET | `/api/weight` | Weight history (`?days=30`) |
| GET | `/api/weight/latest` | Most recent weight entry |

### Routines (7 endpoints)
| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/routines` | List all routines with exercises |
| POST | `/api/routines` | Create routine with exercises |
| GET | `/api/routines/{id}` | Get single routine |
| PUT | `/api/routines/{id}` | Update routine name |
| DELETE | `/api/routines/{id}` | Soft-delete (archive) routine |
| POST | `/api/routines/{id}/exercises` | Add exercise to routine |
| PUT | `/api/routines/{rid}/exercises/{eid}` | Update exercise |
| DELETE | `/api/routines/{rid}/exercises/{eid}` | Remove exercise |

### Workouts (8 endpoints)
| Method | Path | Description |
|--------|------|-------------|
| POST | `/api/workouts/start` | Start session for a routine |
| POST | `/api/workouts/{id}/sets` | Log a completed set |
| PUT | `/api/workouts/{id}/finish` | End workout, compute duration |
| GET | `/api/workouts/history` | Session history (`?days=30`) |
| GET | `/api/workouts/calendar` | Dates with workouts (`?month=2026-04`) |
| GET | `/api/workouts/previous/{routine_id}` | Last session for routine (for "previous" column) |
| POST | `/api/workouts/{id}/feedback` | Submit session feedback (RPE + notes) and trigger recovery updates |
| GET | `/api/workouts/recovery` | Get current muscle recovery states for all muscle groups |


### Meals (6 endpoints)
| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/meals` | Meals for a date (`?date=2026-04-05`) |
| POST | `/api/meals` | Log a meal |
| PUT | `/api/meals/{id}` | Update a meal |
| DELETE | `/api/meals/{id}` | Delete a meal |
| POST | `/api/meals/ai-search` | AI meal nutrition lookup (Claude) |
| GET | `/api/meals/summary` | Daily nutrition totals vs targets |

### Cardio (5 endpoints)
| Method | Path | Description |
|--------|------|-------------|
| POST | `/api/cardio/sessions` | Log cardio session |
| GET | `/api/cardio/sessions` | Recent sessions (`?days=7`) |
| DELETE | `/api/cardio/sessions/{id}` | Delete session |
| POST | `/api/cardio/steps` | Log/upsert step count for date |
| GET | `/api/cardio/steps` | Step history (`?days=7`) |

### AI Reviews (4 endpoints)
| Method | Path | Description |
|--------|------|-------------|
| POST | `/api/ai-reviews/workout` | Generate daily workout review |
| POST | `/api/ai-reviews/meals` | Generate daily meal review |
| POST | `/api/ai-reviews/weekly` | Generate weekly review |
| GET | `/api/ai-reviews/latest` | Latest review per type |

### Dashboard (2 endpoints)
| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/dashboard` | **Composite endpoint** — returns all dashboard data in one call (weight, AI insight, nutrition, strength volume, cardio, streak) |
| GET | `/api/dashboard/weight-trend` | Weight trend chart data (`?days=30`) |

---

## 3. Project Structure

```
backend/
  main.py                       # App init, CORS, router mounting
  config.py                     # Env settings (SUPABASE_URL, SUPABASE_KEY, ANTHROPIC_API_KEY)
  dependencies.py               # get_current_user JWT validation dependency
  database.py                   # Supabase client init

  routers/
    auth.py                     # 4 endpoints
    profiles.py                 # 3 endpoints
    weight.py                   # 3 endpoints
    routines.py                 # 8 endpoints
    workouts.py                 # 8 endpoints
    meals.py                    # 6 endpoints
    cardio.py                   # 5 endpoints
    ai_reviews.py               # 4 endpoints
    dashboard.py                # 2 endpoints

  schemas/                      # Pydantic models (one file per module)
    auth.py, profiles.py, weight.py, routines.py,
    workouts.py, meals.py, cardio.py, ai_reviews.py, dashboard.py

  services/
    auth_service.py             # Supabase Auth wrapper
    calorie_calculator.py       # Mifflin-St Jeor BMR + TDEE + macro split
    ai_service.py               # Claude API for reviews + meal search
    analytics_service.py        # Dashboard query aggregation (asyncio.gather)

  migrations/
    001_initial_schema.sql      # All 10 tables
    002_rls_policies.sql        # RLS on every table
    003_indexes.sql             # All indexes
    004_triggers.sql            # updated_at + profile creation triggers
    005_workout_feedback_recovery.sql # Feedback and muscle recovery tables + RLS + triggers

  pyproject.toml                # UV project configuration
  uv.lock                       # UV dependency lock file
  requirements.txt
  .env.example
```

### Key Dependencies
```
fastapi, uvicorn[standard], pydantic, supabase, python-jose[cryptography], anthropic, httpx, python-dotenv
```

---

## 4. Authentication Flow

- **Supabase Auth handles all auth** — no custom password storage
- Sign-up: FastAPI calls `supabase.auth.sign_up()` → DB trigger creates `profiles` row → return tokens
- Sign-in: FastAPI calls `supabase.auth.sign_in_with_password()` → return tokens
- **JWT validation dependency** on every protected endpoint:
  ```python
  async def get_current_user(authorization: str = Header(...)):
      token = authorization.replace("Bearer ", "")
      payload = jwt.decode(token, SUPABASE_JWT_SECRET, algorithms=["HS256"], audience="authenticated")
      return {"user_id": payload["sub"]}
  ```
- Onboarding: 3 sequential `PUT /api/profiles/me` calls (personal data → app purpose → goal details + calculate plan)

---

## 5. AI Integration Design

### AI Meal Search (`POST /api/meals/ai-search`)
- Uses Claude to estimate nutritional content from a text query (e.g., "Avocado Toast with Poached Eggs")
- Claude's training data has extensive USDA-style nutritional knowledge — no web search needed for MVP
- Returns: `{name, calories, protein_g, carbs_g, fat_g, fiber_g}`

### AI Workout Review (`POST /api/ai-reviews/workout`)
1. Fetch today's session + sets (joined with exercises for muscle group context)
2. Fetch previous session for the same routine (for progression comparison)
3. Prompt Claude: "Review this workout, comment on progression vs last session"
4. Store in `ai_reviews` with `input_snapshot` and `scores` (jsonb)

### AI Meal Review (`POST /api/ai-reviews/meals`)
1. Fetch all meals for the date + user's calorie/macro targets
2. Compute totals vs targets
3. Prompt Claude: "Assess daily intake vs goals, note protein consistency"
4. Store in `ai_reviews`

### AI Weekly Review (`POST /api/ai-reviews/weekly`)
1. Aggregate 7 days: workout count, total volume, meal compliance %, step averages
2. Prompt Claude: "What went well, what fell short, one recommendation"
3. Returns scores like `{training_volume: "+12%", overall: 9.2}` (matches the UI's weekly performance card)
4. Fallback: default review if no data logged

---

## 6. Dashboard Composite Endpoint

`GET /api/dashboard` returns all dashboard data in a single call to minimize Flutter round-trips.

Queries run in parallel via `asyncio.gather`:
- **Weight snapshot**: Latest weight + delta from 7 days ago
- **AI insight**: Latest daily review text
- **Nutrition today**: SUM(meals) for today vs profile targets → calories remaining + macro bars
- **Strength volume**: SUM(reps * weight) grouped by muscle_group for current week
- **Cardio weekly**: AVG(step_count) this week + step goal comparison
- **Streak**: Count consecutive days with any logged activity

All queries hit indexed columns for performance.

---

## 7. Implementation Sequence

### Phase 1: Foundation
- `backend/` project init (`main.py`, `config.py`, `database.py`)
- Supabase project setup, run all 4 migration SQL files
- JWT validation dependency (`dependencies.py`)
- Auth endpoints + profile endpoints + calorie calculator service

### Phase 2: Core Data CRUD
- Weight logging
- Routines + exercises CRUD
- Workout sessions + set logging
- Meals CRUD
- Cardio sessions + steps

### Phase 3: AI Features
- `ai_service.py` with Claude integration
- AI meal search endpoint
- AI review generation (workout, meal, weekly)

### Phase 4: Dashboard & Polish
- `analytics_service.py` with parallel query execution
- Dashboard composite endpoint
- Error handling and validation pass

---

## 8. Verification

1. Run `uvicorn backend.main:app --reload` — confirm startup with no errors
2. Test auth flow: signup → profile creation trigger → onboarding PUT → calculate-plan
3. Test CRUD: create routine → add exercises → start workout → log sets → finish workout
4. Test meals: log meal → AI search → daily summary
5. Test AI reviews: trigger workout review, meal review, weekly review
6. Test dashboard: verify composite endpoint returns all sections with data
7. Verify RLS: confirm user A cannot access user B's data via direct Supabase queries