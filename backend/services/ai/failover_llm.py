"""An ADK model that moves to a backup model when the first one is full, slow or failing.

Imports google-adk, so only import this module lazily.
"""

import asyncio
from collections.abc import AsyncGenerator
import logging
import time
from typing import Any

from google.adk.models._capabilities import LlmCapabilities
from google.adk.models.base_llm import BaseLlm
from google.adk.models.llm_request import LlmRequest
from google.adk.models.llm_response import LlmResponse
from google.genai import types
from pydantic import Field, PrivateAttr

from backend.services.ai.model_limits import ModelRateLimiter
from backend.services.ai.provider import AIUnavailable

logger = logging.getLogger("cutroute.ai.failover")

# Google's documented placeholder for function calls that another model made. A signature from
# a different model, or none at all, is rejected.
_FOREIGN_CALL_SIGNATURE = b"skip_thought_signature_validator"


class FailoverLlm(BaseLlm):
    """Tries each candidate in order, once per request. Build a new one for every estimate.

    List a model twice to retry it. The retry is skipped if the first try timed out.
    """

    candidates: list[BaseLlm]
    limiter: ModelRateLimiter
    attempt_timeout_seconds: float
    # When set, this reply is returned instead of raising once every candidate has failed.
    exhausted_reply: str | None = None
    used_models: list[str] = Field(default_factory=list)

    _last_model: str | None = PrivateAttr(default=None)

    @property
    def capabilities(self) -> LlmCapabilities:
        # One prepared request has to suit every candidate, so claim only the common ground.
        return LlmCapabilities(
            output_schema_and_tools=all(
                c.capabilities.output_schema_and_tools for c in self.candidates
            )
        )

    async def generate_content_async(
        self, llm_request: LlmRequest, stream: bool = False
    ) -> AsyncGenerator[LlmResponse, None]:
        # Stay with the model that answered the previous turn of this estimate.
        ordered = sorted(self.candidates, key=lambda c: c.model != self._last_model)
        last_error: Exception | None = None
        timed_out: set[str] = set()

        for candidate in ordered:
            if candidate.model in timed_out:
                continue
            if not self.limiter.try_acquire(candidate.model):
                logger.info("Model skipped reason=rate_limit model=%s", candidate.model)
                continue

            started = time.monotonic()
            try:
                responses = await asyncio.wait_for(
                    _collect(candidate, self._request_for(llm_request, candidate.model)),
                    timeout=self.attempt_timeout_seconds,
                )
            except Exception as exc:
                last_error = exc
                if isinstance(exc, TimeoutError):
                    timed_out.add(candidate.model)
                status = getattr(exc, "code", None)
                if status == 429:
                    self.limiter.note_quota_error(candidate.model, getattr(exc, "details", None))
                logger.warning(
                    "Model failed error_type=%s status=%s model=%s elapsed_ms=%d",
                    type(exc).__name__,
                    status if isinstance(status, int) else "none",
                    candidate.model,
                    round((time.monotonic() - started) * 1000),
                )
                continue

            if not any(r.content and r.content.parts for r in responses):
                logger.warning("Model returned nothing model=%s", candidate.model)
                continue

            self._last_model = candidate.model
            self.used_models.append(candidate.model)
            for response in responses:
                yield response
            return

        if self.exhausted_reply is not None:
            yield LlmResponse(
                content=types.Content(
                    role="model", parts=[types.Part.from_text(text=self.exhausted_reply)]
                )
            )
            return
        raise last_error or AIUnavailable("No model has requests left.")

    def _request_for(self, llm_request: LlmRequest, model: str) -> LlmRequest:
        """Copy the request, because sending one modifies it."""
        contents = list(llm_request.contents)
        if self._last_model is not None and self._last_model != model:
            contents = [_without_foreign_thoughts(c) for c in contents]
        config = llm_request.config.model_copy()
        config.tools = list(config.tools) if config.tools else config.tools
        if config.http_options is not None:
            config.http_options = config.http_options.model_copy(deep=True)
        return llm_request.model_copy(
            update={"model": model, "contents": contents, "config": config}
        )


async def _collect(llm: BaseLlm, request: LlmRequest) -> list[LlmResponse]:
    return [response async for response in llm.generate_content_async(request)]


def _without_foreign_thoughts(content: types.Content) -> types.Content:
    parts: list[Any] = []
    for part in content.parts or []:
        if part.thought:
            continue
        if part.function_call is not None:
            part = part.model_copy(update={"thought_signature": _FOREIGN_CALL_SIGNATURE})
        elif part.thought_signature is not None:
            part = part.model_copy(update={"thought_signature": None})
        parts.append(part)
    return content.model_copy(update={"parts": parts})
