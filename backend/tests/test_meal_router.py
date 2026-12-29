import asyncio
import json
import logging

import httpx
import pytest

from backend.services.ai.meal_router import DEFAULT_ROUTE, MealComplexityRouter
from backend.services.ai.model_limits import ModelLimits, ModelRateLimiter
from backend.services.ai.provider import ImageInput

MODEL = "gemini-decision-2"


def _router(handler, limiter: ModelRateLimiter | None = None, **kwargs) -> MealComplexityRouter:
    return MealComplexityRouter(
        api_key="secret-key",
        model=MODEL,
        limiter=limiter or ModelRateLimiter(),
        transport=httpx.MockTransport(handler),
        **kwargs,
    )


def _answer(score: object) -> httpx.Response:
    return httpx.Response(200, json={"answers": {"complexity": {"type": "score", "score": score}}})


@pytest.mark.asyncio
@pytest.mark.parametrize(
    ("score", "is_complex"), [(0, False), (1.11, False), (1.39, False), (1.4, True), (2, True)]
)
async def test_score_decides_the_route(score, is_complex):
    route = await _router(lambda request: _answer(score)).route(text="poha", image=None)
    assert (route.is_complex, route.score) == (is_complex, score)


@pytest.mark.asyncio
async def test_sends_the_description_and_a_low_resolution_photo():
    seen: list[httpx.Request] = []

    def handler(request: httpx.Request) -> httpx.Response:
        seen.append(request)
        return _answer(0.5)

    image = ImageInput(data=b"abc", mime_type="image/jpeg")
    await _router(handler).route(text="2 eggs", image=image)

    body = json.loads(seen[0].content)
    assert seen[0].headers["x-goog-api-key"] == "secret-key"
    assert body["model"] == MODEL
    assert body["input"] == [
        {"type": "text", "text": "2 eggs"},
        {"type": "image", "data": "YWJj", "mime_type": "image/jpeg", "resolution": "low"},
    ]


def _raise(exc: Exception):
    def handler(request: httpx.Request) -> httpx.Response:
        raise exc

    return handler


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "handler",
    [
        lambda request: httpx.Response(500, json={"error": {}}),
        lambda request: httpx.Response(400, json={"error": {"code": "safety"}}),
        lambda request: httpx.Response(200, text="not json"),
        lambda request: httpx.Response(200, json=[]),
        lambda request: httpx.Response(200, json={"answers": {}}),
        lambda request: _answer(None),
        lambda request: _answer(True),
        lambda request: _answer(7),
        _raise(httpx.ConnectError("down")),
        _raise(httpx.ReadTimeout("slow")),
    ],
)
async def test_any_failure_uses_the_default_route(handler):
    assert await _router(handler).route(text="poha", image=None) == DEFAULT_ROUTE


@pytest.mark.asyncio
async def test_slow_router_is_cut_off():
    async def handler(request: httpx.Request) -> httpx.Response:
        await asyncio.sleep(5)
        return _answer(2)

    router = _router(handler, timeout_seconds=0.02)
    assert await asyncio.wait_for(router.route(text="poha", image=None), 1) == DEFAULT_ROUTE


@pytest.mark.asyncio
async def test_full_or_refused_router_is_not_called_again():
    calls = 0

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(429, json={"error": {"code": 429}})

    refused = _router(handler)
    for _ in range(3):
        assert await refused.route(text="poha", image=None) == DEFAULT_ROUTE
    assert calls == 1

    full = _router(handler, ModelRateLimiter({MODEL: ModelLimits(0, 0)}))
    assert await full.route(text="poha", image=None) == DEFAULT_ROUTE
    assert calls == 1


@pytest.mark.asyncio
async def test_logs_never_contain_the_meal_or_key(caplog):
    with caplog.at_level(logging.DEBUG, logger="cutroute"):
        await _router(lambda request: _answer(1.9)).route(text="SECRET_MEAL", image=None)
        await _router(_raise(httpx.ConnectError("SECRET_MEAL"))).route(text="SECRET_MEAL", image=None)
    assert "complex=True" in caplog.text
    assert "SECRET_MEAL" not in caplog.text
    assert "secret-key" not in caplog.text
