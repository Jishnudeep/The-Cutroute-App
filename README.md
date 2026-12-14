# CutRoute - AI-Powered Fitness & Nutrition Tracker

CutRoute is a modern, aesthetic, and AI-driven fitness application designed to help users track their strength training, nutrition, and cardio progression with ease.

## 🚀 Key Features

- **Modern Dashboard**: Comprehensive analytics for strength, nutrition, and cardio.
- **Workout Tracking**: Log routines, exercises, and sets with historical performance context.
- **Workout Feedback & Muscle Recovery**: Log perceived exertion (RPE) and track real-time muscle recovery timelines using an interactive anatomical silhouette.
- **Calorie & Macro Tracking**: Log meals by day, track daily calorie and macro totals against your targets, repeat recent meals, and optionally estimate calories and macros from a photo or short description (via Google Gemini).
- **Cardio & Steps Tracking**: Log cardio sessions (activity, intensity, duration, optional distance and calories burned), record daily steps, and view a 7-day summary alongside recent sessions.
- **AI Day Reviews**: Personalized feedback on workout performance and nutritional consistency.
- **Weekly Progress Reports**: Automated summaries of your week-over-week gains and habits.

## 🛠 Tech Stack

- **Frontend**: Flutter / Dart (UI designed using Google's Stitch)
- **Backend**: Python / FastAPI / Supabase (using `uv` package manager)
- **Design**: Minimalist & Premium UI with Glassmorphism and Modern Typography.

## 📁 Project Structure

- `cutroute-ui/`: The main Flutter mobile application.
- `backend/`: The FastAPI + Supabase backend API.
- `stitch_assets/`: Design reference layouts and mockup pages.

## 🏁 Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install)
- [Dart SDK](https://dart.dev/get-started)
- [Python 3.9+](https://www.python.org/downloads/) (for backend)

### Installation

1. Clone the repository:
   ```bash
   git clone https://github.com/Jishnudeep/The-Cutroute-App.git
   ```
2. Navigate to the UI directory:
   ```bash
   cd cutroute-ui
   ```
3. Install dependencies:
   ```bash
   flutter pub get
   ```
4. Run the app:
   ```bash
   flutter run
   ```

### Backend Environment

Copy `backend/.env.example` to `backend/.env` and set your Supabase credentials. To enable meal estimates from a photo or short description, the owner adds `GEMINI_API_KEY` to `backend/.env` (leaving it blank disables estimates cleanly). Optional estimate settings in `backend/.env`:

- `GEMINI_MODEL` (default `gemini-3.5-flash-lite`)
- `ESTIMATE_DAILY_CAP` (default `30` per user per local day)
- `ESTIMATE_PER_MINUTE` (default `6` per user per minute)

## 📄 License

This project is licensed under the MIT License.
