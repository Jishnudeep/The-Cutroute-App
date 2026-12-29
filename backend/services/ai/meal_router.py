"""Asks the Gemini Decisions API how complex a meal is, to pick the model that estimates it."""

import asyncio
import base64
from dataclasses import dataclass
import logging
import math
import time

import httpx

from backend.services.ai.model_limits import ModelRateLimiter
from backend.services.ai.provider import ImageInput

logger = logging.getLogger("cutroute.ai.meal_router")

GEMINI_DECISIONS_URL = "https://generativelanguage.googleapis.com/v1beta/decisions"
ROUTER_TIMEOUT_SECONDS = 3.0

# Scores run from 0 to 2. On sample meals (29 December 2026, gemini-decision-2) ordinary ones
# such as "plate of poha" scored up to 1.11 and complex ones, such as a shared home-cooked
# biryani, at least 1.69. Check samples again before changing the model or the wording.
COMPLEX_SCORE = 1.4

_QUESTION_KEY = "complexity"
_QUESTIONS = {
    _QUESTION_KEY: {
        "type": "score",
        "instructions": (
            "How hard is it to estimate the calories and macros of the meal in the input?"
        ),
        "criteria": [
            "Simple: common foods, a packaged product or a known restaurant item, with amounts "
            "stated or an obvious standard serving.",
            "Moderate: several separate common foods, or one ordinary dish whose portion must "
            "be assumed.",
            "Complex: a mixed or home-cooked dish with several ingredients, unusual cooking or "
            "swaps, shared or partly eaten portions, or amounts that need working out.",
        ],
    }
}


@dataclass(frozen=True)
class MealRoute:
    is_complex: bool
    score: float | None = None


# Used whenever the router can't answer: the everyday model has far more daily requests.
DEFAULT_ROUTE = MealRoute(is_complex=False)


class MealComplexityRouter:
    def __init__(
        self,
        *,
        api_key: str,
        model: str,
        limiter: ModelRateLimiter,
        transport: httpx.AsyncBaseTransport | None = None,
        timeout_seconds: float = ROUTER_TIMEOUT_SECONDS,
    ) -> None:
        self._api_key = api_key
        self._model = model
        self._limiter = limiter
        self._transport = transport
        self._timeout_seconds = timeout_seconds

    async def route(self, *, text: str | None, image: ImageInput | None) -> MealRoute:
        """Score the meal. Never raises: any problem gives DEFAULT_ROUTE."""
        if not self._limiter.try_acquire(self._model):
            logger.info("Meal routing skipped reason=rate_limit model=%s", self._model)
            return DEFAULT_ROUTE

        parts: list[dict[str, str]] = []
        if text is not None:
            parts.append({"type": "text", "text": text})
        if image is not None:
            parts.append(
                {
                    "type": "image",
                    "data": base64.b64encode(image.data).decode("ascii"),
                    "mime_type": image.mime_type,
                    "resolution": "low",
                }
            )

        started = time.monotonic()
        try:
            async with httpx.AsyncClient(
                timeout=httpx.Timeout(self._timeout_seconds),
                transport=self._transport,
            ) as client:
                response = await asyncio.wait_for(
                    client.post(
                        GEMINI_DECISIONS_URL,
                        headers={"x-goog-api-key": self._api_key},
                        json={"model": self._model, "input": parts, "questions": _QUESTIONS},
                    ),
                    timeout=self._timeout_seconds,
                )
            body = response.json()
            if response.status_code == 429:
                self._limiter.note_quota_error(self._model, body)
            score = _read_score(body) if response.status_code == 200 else None
        except Exception as exc:
            logger.warning(
                "Meal routing failed error_type=%s model=%s elapsed_ms=%d",
                type(exc).__name__,
                self._model,
                round((time.monotonic() - started) * 1000),
            )
            return DEFAULT_ROUTE

        elapsed_ms = round((time.monotonic() - started) * 1000)
        if score is None:
            logger.warning(
                "Meal routing failed status=%d model=%s elapsed_ms=%d",
                response.status_code,
                self._model,
                elapsed_ms,
            )
            return DEFAULT_ROUTE

        route = MealRoute(is_complex=score >= COMPLEX_SCORE, score=score)
        logger.info(
            "Meal routed complex=%s score=%.2f model=%s elapsed_ms=%d",
            route.is_complex,
            score,
            self._model,
            elapsed_ms,
        )
        return route


def _read_score(body: object) -> float | None:
    answers = body.get("answers") if isinstance(body, dict) else None
    answer = answers.get(_QUESTION_KEY) if isinstance(answers, dict) else None
    score = answer.get("score") if isinstance(answer, dict) else None
    if isinstance(score, bool) or not isinstance(score, (int, float)):
        return None
    value = float(score)
    top_level = len(_QUESTIONS[_QUESTION_KEY]["criteria"]) - 1
    if not math.isfinite(value) or not 0 <= value <= top_level:
        return None
    return value
