from backend.config import settings
from backend.services.ai.gemini import GeminiProvider
from backend.services.ai.provider import AIProvider, AIUnavailable, ImageInput


def get_ai_provider() -> AIProvider:
    return GeminiProvider(
        api_key=settings.GEMINI_API_KEY,
        model=settings.GEMINI_MODEL,
    )


__all__ = ["AIProvider", "AIUnavailable", "ImageInput", "get_ai_provider"]
