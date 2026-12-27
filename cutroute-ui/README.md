# CutRoute app

This folder contains the CutRoute Flutter app.

## Run

From this folder:

```bash
flutter pub get
flutter run
```

By default, the app calls `http://10.0.2.2:8000` (the host computer from an Android emulator); pass `--dart-define=API_BASE_URL=<url>` to use a different backend address.

## Test

From this folder:

```bash
flutter analyze
flutter test
```

See the root [README.md](../README.md) for backend setup, environment variables, database migrations, privacy details, and release builds.
