import asyncio
import logging
from typing import Any

from google.adk.models._capabilities import LlmCapabilities
from google.adk.models.base_llm import BaseLlm
from google.adk.models.llm_request import LlmRequest
from google.adk.models.llm_response import LlmResponse
from google.genai import types
from google.genai.errors import ClientError, ServerError
from pydantic import Field
import pytest

from backend.services.ai.failover_llm import FailoverLlm
from backend.services.ai.model_limits import ModelLimits, ModelRateLimiter
from backend.services.ai.provider import AIUnavailable


class ScriptedLlm(BaseLlm):
    script: list[Any] = Field(default_factory=list)
    requests: list[Any] = Field(default_factory=list)

    @property
    def capabilities(self) -> LlmCapabilities:
        return LlmCapabilities()

    async def generate_content_async(self, llm_request, stream=False):
        self.requests.append(llm_request)
        # The real model edits the request it is given.
        llm_request.contents.append("edited")
        llm_request.config.tools.append("edited")
        item = self.script.pop(0)
        if isinstance(item, BaseException):
            raise item
        if item == "hang":
            await asyncio.sleep(5)
        yield item


def _reply(text: str) -> LlmResponse:
    return LlmResponse(
        content=types.Content(role="model", parts=[types.Part.from_text(text=text)])
    )


def _request(*contents: types.Content) -> LlmRequest:
    return LlmRequest(
        model="first",
        contents=list(contents),
        config=types.GenerateContentConfig(tools=[types.Tool(google_search=types.GoogleSearch())]),
    )


def _failover(first: ScriptedLlm, second: ScriptedLlm, **kwargs) -> FailoverLlm:
    return FailoverLlm(
        model="first",
        candidates=[first, second],
        limiter=kwargs.pop("limiter", ModelRateLimiter()),
        attempt_timeout_seconds=kwargs.pop("attempt_timeout_seconds", 1.0),
        **kwargs,
    )


async def _text(llm: FailoverLlm, request: LlmRequest | None = None) -> str:
    responses = [r async for r in llm.generate_content_async(request or _request())]
    return responses[0].content.parts[0].text


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "failure",
    [
        ServerError(503, {"error": {"code": 503}}),
        ClientError(400, {"error": {"code": 400}}),
        RuntimeError("boom"),
        LlmResponse(error_code="SAFETY"),
        "hang",
    ],
)
async def test_moves_to_the_backup_on_any_failure(failure):
    first = ScriptedLlm(model="first", script=[failure])
    second = ScriptedLlm(model="second", script=[_reply("ok")])
    llm = _failover(first, second, attempt_timeout_seconds=0.05)
    request = _request()

    assert await _text(llm, request) == "ok"
    assert llm.used_models == ["second"]
    # The backup gets a clean copy addressed to it, and the caller's request is untouched.
    assert second.requests[0].model == "second"
    assert second.requests[0].contents == ["edited"]
    assert len(second.requests[0].config.tools) == 2
    assert request.contents == []
    assert len(request.config.tools) == 1


@pytest.mark.asyncio
async def test_full_model_is_skipped_and_quota_error_blocks_it_next_time():
    limiter = ModelRateLimiter({"first": ModelLimits(per_minute=0, per_day=0)})
    first = ScriptedLlm(model="first")
    second = ScriptedLlm(model="second", script=[_reply("ok")])
    assert await _text(_failover(first, second, limiter=limiter)) == "ok"
    assert first.requests == []

    limiter = ModelRateLimiter()
    first = ScriptedLlm(model="first", script=[ClientError(429, {"error": {"code": 429}})])
    second = ScriptedLlm(model="second", script=[_reply("a"), _reply("b")])
    assert await _text(_failover(first, second, limiter=limiter)) == "a"
    assert await _text(_failover(first, second, limiter=limiter)) == "b"
    assert len(first.requests) == 1


@pytest.mark.asyncio
@pytest.mark.parametrize(
    ("failure", "expected"),
    [
        (ServerError(503, {"error": {"code": 503}}), "retried"),
        ("hang", "backup"),
        (ClientError(429, {"error": {"code": 429}}), "backup"),
    ],
)
async def test_retries_a_busy_model_but_not_a_slow_or_full_one(failure, expected):
    first = ScriptedLlm(model="first", script=[failure, _reply("retried")])
    llm = FailoverLlm(
        model="first",
        candidates=[first, first, ScriptedLlm(model="second", script=[_reply("backup")])],
        limiter=ModelRateLimiter(),
        attempt_timeout_seconds=0.05,
    )
    assert await _text(llm) == expected


@pytest.mark.asyncio
async def test_stays_with_the_model_that_answered_the_last_turn():
    first = ScriptedLlm(model="first", script=[RuntimeError("busy")])
    second = ScriptedLlm(model="second", script=[_reply("one"), _reply("two")])
    llm = _failover(first, second)
    assert await _text(llm) == "one"
    assert await _text(llm) == "two"
    assert len(first.requests) == 1


@pytest.mark.asyncio
async def test_switching_mid_estimate_replaces_the_other_models_thoughts():
    call = types.Part(
        function_call=types.FunctionCall(name="search", args={}), thought_signature=b"first-only"
    )
    history = [
        types.Content(role="user", parts=[types.Part.from_text(text="meal")]),
        types.Content(role="model", parts=[types.Part(text="thinking", thought=True), call]),
    ]
    first = ScriptedLlm(model="first", script=[_reply("one"), RuntimeError("busy")])
    second = ScriptedLlm(model="second", script=[_reply("two")])
    llm = _failover(first, second)
    await _text(llm)
    assert await _text(llm, _request(*history)) == "two"

    # The model that made the call sees its own signature; the backup sees the placeholder.
    assert first.requests[1].contents[1].parts[1].thought_signature == b"first-only"
    (sent,) = second.requests[0].contents[1].parts
    assert sent.function_call.name == "search"
    assert sent.thought_signature == b"skip_thought_signature_validator"
    assert call.thought_signature == b"first-only"


@pytest.mark.asyncio
async def test_exhausted_models_reply_or_raise():
    def failing() -> tuple[ScriptedLlm, ScriptedLlm]:
        return (
            ScriptedLlm(model="first", script=[RuntimeError("a")]),
            ScriptedLlm(model="second", script=[RuntimeError("b")]),
        )

    assert await _text(_failover(*failing(), exhausted_reply="no search")) == "no search"
    with pytest.raises(RuntimeError, match="b"):
        await _text(_failover(*failing()))

    full = ModelRateLimiter({"first": ModelLimits(0, 0), "second": ModelLimits(0, 0)})
    with pytest.raises(AIUnavailable):
        await _text(_failover(*failing(), limiter=full))


@pytest.mark.asyncio
async def test_cancellation_is_not_treated_as_a_failure():
    second = ScriptedLlm(model="second", script=[_reply("ok")])
    llm = _failover(ScriptedLlm(model="first", script=["hang"]), second)
    task = asyncio.create_task(_text(llm))
    await asyncio.sleep(0.02)
    task.cancel()
    with pytest.raises(asyncio.CancelledError):
        await task
    assert second.requests == []


@pytest.mark.asyncio
async def test_logs_leave_out_error_messages(caplog):
    first = ScriptedLlm(model="first", script=[RuntimeError("SECRET_MEAL")])
    with caplog.at_level(logging.DEBUG, logger="cutroute"):
        await _text(_failover(first, ScriptedLlm(model="second", script=[_reply("ok")])))
    assert "error_type=RuntimeError" in caplog.text
    assert "SECRET_MEAL" not in caplog.text
