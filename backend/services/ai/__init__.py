from backend.config import settings
from backend.services.ai.gemini import GeminiProvider
from backend.services.ai.meal_search_estimate import MealSearchEstimator
from backend.services.ai.provider import AIProvider, AIUnavailable, ImageInput


def get_ai_provider() -> AIProvider:
    return GeminiProvider(
        api_key=settings.GEMINI_API_KEY,
        model=settings.GEMINI_MODEL,
    )


def get_meal_search_estimator() -> MealSearchEstimator | None:
    if not settings.GEMINI_API_KEY:
        return None
    return MealSearchEstimator(
        api_key=settings.GEMINI_API_KEY,
        model=settings.GEMINI_MODEL,
        search_model_name=settings.GEMINI_SEARCH_MODEL,
    )


__all__ = [
    "AIProvider",
    "AIUnavailable",
    "ImageInput",
    "MealSearchEstimator",
    "get_ai_provider",
    "get_meal_search_estimator",
]
