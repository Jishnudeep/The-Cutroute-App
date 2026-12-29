import asyncio
import base64
import json
import logging
import time

import httpx

from backend.services.ai.model_limits import ModelRateLimiter
from backend.services.ai.provider import AIUnavailable, ImageInput

logger = logging.getLogger("cutroute.ai.gemini")

GEMINI_INTERACTIONS_URL = "https://generativelanguage.googleapis.com/v1beta/interactions"
DEFAULT_TIMEOUT_SECONDS = 15.0


class GeminiProvider:
    """Google Gemini Interactions API client (the sole module aware of Google)."""

    def __init__(
        self,
        *,
        api_key: str | None,
        model: str,
        transport: httpx.AsyncBaseTransport | None = None,
        timeout_seconds: float = DEFAULT_TIMEOUT_SECONDS,
        limiter: ModelRateLimiter | None = None,
    ) -> None:
        self._api_key = api_key.strip() if isinstance(api_key, str) else None
        self._model = model
        self._transport = transport
        self.timeout_seconds = timeout_seconds
        self._limiter = limiter

    @property
    def is_configured(self) -> bool:
        return bool(self._api_key)

    async def generate_json(
        self,
        *,
        instructions: str,
        text: str | None,
        image: ImageInput | None,
        schema: dict,
    ) -> dict:
        if not self._api_key:
            raise AIUnavailable("AI provider key is not configured.")

        input_parts: list[dict[str, str]] = []
        if image is not None:
            input_parts.append(
                {
                    "type": "image",
                    "mime_type": image.mime_type,
                    "data": base64.b64encode(image.data).decode("ascii"),
                }
            )
        if text is not None:
            input_parts.append({"type": "text", "text": text})

        payload = {
            "model": self._model,
            "store": False,
            "system_instruction": instructions,
            "input": input_parts,
            "response_format": {
                "type": "text",
                "mime_type": "application/json",
                "schema": schema,
            },
            "generation_config": {
                "thinking_level": "low",
                "max_output_tokens": 4096,
            },
        }
        headers = {
            "x-goog-api-key": self._api_key,
            "Content-Type": "application/json",
        }

        # Counted but never refused here: this is the last resort, and Google has the final say.
        if self._limiter is not None:
            self._limiter.record(self._model)

        started = time.monotonic()
        try:
            async with httpx.AsyncClient(
                timeout=httpx.Timeout(self.timeout_seconds),
                transport=self._transport,
            ) as client:
                response = await asyncio.wait_for(
                    client.post(GEMINI_INTERACTIONS_URL, headers=headers, json=payload),
                    timeout=self.timeout_seconds,
                )
        except (httpx.TimeoutException, asyncio.TimeoutError):
            elapsed_ms = round((time.monotonic() - started) * 1000)
            logger.warning(
                "Gemini request timed out model=%s elapsed_ms=%d",
                self._model,
                elapsed_ms,
            )
            raise AIUnavailable("AI request timed out.") from None
        except httpx.HTTPError as exc:
            elapsed_ms = round((time.monotonic() - started) * 1000)
            logger.warning(
                "Gemini transport error type=%s model=%s elapsed_ms=%d",
                type(exc).__name__,
                self._model,
                elapsed_ms,
            )
            raise AIUnavailable("AI transport error.") from None

        elapsed_ms = round((time.monotonic() - started) * 1000)
        if response.status_code != 200:
            logger.warning(
                "Gemini request failed status=%d model=%s elapsed_ms=%d",
                response.status_code,
                self._model,
                elapsed_ms,
            )
            if response.status_code == 429 and self._limiter is not None:
                try:
                    error_body = response.json()
                except ValueError:
                    error_body = None
                self._limiter.note_quota_error(self._model, error_body)
            raise AIUnavailable("AI request failed.")

        try:
            data = response.json()
        except ValueError:
            logger.warning(
                "Gemini returned non-JSON body status=200 model=%s elapsed_ms=%d",
                self._model,
                elapsed_ms,
            )
            raise AIUnavailable("AI returned invalid JSON.") from None

        parsed = _extract_interactions_json(data)
        if parsed is None:
            logger.warning(
                "Gemini unexpected response shape status=200 model=%s elapsed_ms=%d",
                self._model,
                elapsed_ms,
            )
            raise AIUnavailable("AI response shape was unexpected.")

        logger.info(
            "Gemini request succeeded status=200 model=%s elapsed_ms=%d",
            self._model,
            elapsed_ms,
        )
        return parsed


def _extract_interactions_json(data: object) -> dict | None:
    if not isinstance(data, dict):
        return None
    if data.get("status") != "completed":
        return None
    steps = data.get("steps")
    if not isinstance(steps, list):
        return None

    text_chunks: list[str] = []
    for step in steps:
        if not isinstance(step, dict):
            continue
        if step.get("type") != "model_output":
            continue
        content = step.get("content")
        if not isinstance(content, list):
            continue
        for item in content:
            if (
                isinstance(item, dict)
                and item.get("type") == "text"
                and isinstance(item.get("text"), str)
            ):
                text_chunks.append(item["text"])

    if not text_chunks:
        return None

    combined = "".join(text_chunks).strip()
    if not combined:
        return None
    try:
        parsed = json.loads(combined)
    except ValueError:
        return None
    if not isinstance(parsed, dict):
        return None
    return parsed
