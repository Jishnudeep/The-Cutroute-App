from backend.config import settings
from backend.services.ai.gemini import GeminiProvider
from backend.services.ai.meal_router import MealComplexityRouter
from backend.services.ai.meal_search_estimate import MealSearchEstimator
from backend.services.ai.model_limits import FREE_TIER_LIMITS, ModelRateLimiter
from backend.services.ai.provider import AIProvider, AIUnavailable, ImageInput


# Shared by the whole process, because Google's limits are per project.
_model_limiter = ModelRateLimiter(FREE_TIER_LIMITS if settings.GEMINI_FREE_TIER else None)


def get_ai_provider() -> AIProvider:
    return GeminiProvider(
        api_key=settings.GEMINI_API_KEY,
        model=settings.GEMINI_MODEL,
        limiter=_model_limiter,
    )


def get_backup_ai_provider() -> AIProvider | None:
    """The other estimate model, for when the direct request to GEMINI_MODEL fails too."""
    if not settings.GEMINI_API_KEY or settings.GEMINI_COMPLEX_MODEL == settings.GEMINI_MODEL:
        return None
    return GeminiProvider(
        api_key=settings.GEMINI_API_KEY,
        model=settings.GEMINI_COMPLEX_MODEL,
        limiter=_model_limiter,
    )


def get_meal_search_estimator() -> MealSearchEstimator | None:
    if not settings.GEMINI_API_KEY:
        return None
    return MealSearchEstimator(
        api_key=settings.GEMINI_API_KEY,
        model=settings.GEMINI_MODEL,
        complex_model_name=settings.GEMINI_COMPLEX_MODEL,
        search_model_name=settings.GEMINI_SEARCH_MODEL,
        search_backup_model_name=settings.GEMINI_SEARCH_BACKUP_MODEL,
        router=MealComplexityRouter(
            api_key=settings.GEMINI_API_KEY,
            model=settings.GEMINI_ROUTER_MODEL,
            limiter=_model_limiter,
        ),
        limiter=_model_limiter,
    )


__all__ = [
    "AIProvider",
    "AIUnavailable",
    "ImageInput",
    "MealSearchEstimator",
    "get_ai_provider",
    "get_backup_ai_provider",
    "get_meal_search_estimator",
]
