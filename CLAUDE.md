# CutRoute Developer Guidelines

This developer guideline documents standard commands and active code reviews/plans for CutRoute.

## Active Reviews & Plans
- **System Integration Review**: [reviews/system_integration_review.md](file:///e:/Gen%20AI%20Projects/CutRoute/reviews/system_integration_review.md)
- **Backend Code Review**: [reviews/python_code_review.md](file:///e:/Gen%20AI%20Projects/CutRoute/reviews/python_code_review.md)
- **Backend Implementation Plan**: [BACKEND_IMPLEMENTATION_PLAN.md](file:///e:/Gen%20AI%20Projects/CutRoute/BACKEND_IMPLEMENTATION_PLAN.md)
- **Flutter Code Review**: [reviews/flutter_code_review.md](file:///e:/Gen%20AI%20Projects/CutRoute/reviews/flutter_code_review.md)
- **Flutter Implementation Plan**: [reviews/flutter_implementation_plan.md](file:///e:/Gen%20AI%20Projects/CutRoute/reviews/flutter_implementation_plan.md)

## Command Reference

### Backend (Python FastAPI)
- **Run server**: `uv run uvicorn backend.main:app --reload`
- **Install dependencies**: `uv pip install -r backend/requirements.txt`
- **Freeze dependencies**: `uv pip freeze`
- **Run tests**: `uv run pytest` (when configured)

### Frontend (Flutter)
- **Run application**: `flutter run`
- **Install packages**: `flutter pub get`
- **Analyze code**: `flutter analyze`
- **Format code**: `dart format .`

## Code Guidelines & Standards
1. **Timezones**: Always use timezone-aware UTC datetimes via `datetime.now(timezone.utc)`. Never use naive `datetime.now()`.
2. **Type Hints**: Use native Python 3.12+ type annotations (e.g. `list[str]` instead of `List[str]`, `str | None` instead of `Optional[str]`).
3. **Database Access**: Always use per-request `AsyncClient` carrying the user JWT to respect Row Level Security (RLS). Do not use the global sync singleton.
4. **Error Handling**: Log exceptions using the `logging` framework instead of swallowing them with bare `except: pass`.
5. **CORS**: Ensure `allow_origins` lists explicit developer origins when `allow_credentials=True`.
