import asyncio
import base64
import dataclasses
from datetime import datetime, timezone
import functools
import logging
import os
from pathlib import Path
import struct
import subprocess
import sys
from types import SimpleNamespace
from typing import Any
import zlib

# google_llm annotates a field with genai.Client, so it must be imported before a test
# replaces that class.
from google.adk.models import google_llm  # noqa: F401
from google.adk.models._capabilities import LlmCapabilities
from google.adk.models.base_llm import BaseLlm
from google.adk.models.llm_response import LlmResponse
from google.genai import types
from google.genai.errors import ClientError
from pydantic import ConfigDict, Field
import pytest

from backend.main import app
from backend.routers.meals import (
    get_ai_provider,
    get_estimate_rate_limiter,
    get_meal_search_estimator,
)
from backend.schemas.common import MealSource
from backend.schemas.meals import (
    EstimateSource,
    EstimatedDish,
    EstimatedTotals,
    MealEstimateResponse,
)
from backend.services.ai import meal_search_estimate
from backend.services.ai.meal_estimate import NoFoodFoundError
from backend.services.ai.meal_search_estimate import (
    MealSearchEstimator,
    _append_unique_grounding,
    estimate_meal_with_fallback,
    extract_sources_from_grounding,
)
from backend.services.ai.meal_router import MealRoute
from backend.services.ai.provider import AIUnavailable, ImageInput
from backend.services.ai.rate_limit import EstimateRateLimiter


def _make_jpeg(*segments: tuple[int, bytes]) -> bytes:
    parts = [b"\xff\xd8"]
    for marker, payload in segments:
        parts.append(bytes([0xFF, marker]) + struct.pack(">H", len(payload) + 2) + payload)
    parts.append(b"\xff\xda\x00\x04\x01\x00\x11\x22\xff\xd9")
    return b"".join(parts)


def _make_png(*extra_chunks: tuple[bytes, bytes]) -> bytes:
    def _chunk(chunk_type: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
    idat = zlib.compress(b"\x00\xff\x00\x00")
    chunks = [_chunk(b"IHDR", ihdr)] + [_chunk(t, d) for t, d in extra_chunks]
    chunks.extend([_chunk(b"IDAT", idat), _chunk(b"IEND", b"")])
    return b"\x89PNG\r\n\x1a\n" + b"".join(chunks)


class StubFallbackProvider:
    def __init__(self, response: dict | None = None, *, error: Exception | None = None):
        self.response = response or {
            "dishes": [
                {
                    "name": "Fallback bowl",
                    "calories": 410,
                    "protein_g": 30.0,
                    "carbs_g": 45.0,
                    "fat_g": 12.0,
                }
            ],
            "confidence": "medium",
        }
        self.error = error
        self.is_configured = True
        self.calls: list[dict] = []

    async def generate_json(
        self,
        *,
        instructions: str,
        text: str | None,
        image: ImageInput | None,
        schema: dict,
    ) -> dict:
        self.calls.append(
            {
                "instructions": instructions,
                "text": text,
                "image": image,
                "schema": schema,
            }
        )
        if self.error is not None:
            raise self.error
        return self.response


class FakeLlm(BaseLlm):
    model: str = "gemini-2.5-flash-lite"
    script: list[Any] = Field(default_factory=list)
    requests: list[Any] = Field(default_factory=list)
    model_config = ConfigDict(arbitrary_types_allowed=True)

    @property
    def capabilities(self) -> LlmCapabilities:
        return LlmCapabilities(output_schema_and_tools=False)

    async def generate_content_async(self, llm_request, stream: bool = False):
        self.requests.append(llm_request)
        if not self.script:
            raise RuntimeError("FakeLlm script exhausted")
        item = self.script.pop(0)
        if isinstance(item, BaseException):
            raise item
        if callable(item):
            item = item(llm_request)
        yield item


def _make_sample_grounding(
    *,
    chunks: list[tuple[str | None, str | None, str | None]],
    support_indices: list[list[int]] | None = None,
    rendered_html: str | None = None,
) -> types.GroundingMetadata:
    return types.GroundingMetadata(
        grounding_chunks=[
            types.GroundingChunk(
                web=types.GroundingChunkWeb(uri=uri, title=title, domain=domain)
            )
            for uri, title, domain in chunks
        ],
        grounding_supports=[
            types.GroundingSupport(grounding_chunk_indices=idxs)
            for idxs in (support_indices or [])
        ],
        search_entry_point=(
            types.SearchEntryPoint(rendered_content=rendered_html)
            if rendered_html is not None
            else None
        ),
    )


def _sample_response(
    *,
    sources: list[EstimateSource] | None = None,
    suggestions_html: str | None = None,
    source: MealSource = MealSource.TEXT,
) -> MealEstimateResponse:
    return MealEstimateResponse(
        dishes=[
            EstimatedDish(
                name="Chicken bowl",
                calories=520,
                protein_g=42.0,
                carbs_g=55.0,
                fat_g=14.0,
            )
        ],
        total=EstimatedTotals(
            calories=520,
            protein_g=42.0,
            carbs_g=55.0,
            fat_g=14.0,
        ),
        confidence="high",
        source=source,
        sources=sources or [],
        search_suggestions_html=suggestions_html,
    )


# --- Grounding source extraction (pure function) ---

def test_extract_sources_ranks_by_support_count_preserves_ties_and_caps_at_three():
    meta = _make_sample_grounding(
        chunks=[
            ("https://vertexaisearch.cloud.google.com/grounding-api-redirect/zero", "Zero", "zero.example"),
            ("https://vertexaisearch.cloud.google.com/grounding-api-redirect/tie-a", "Tie A", "tiea.example"),
            ("https://vertexaisearch.cloud.google.com/grounding-api-redirect/top", "Top", "top.example"),
            ("https://vertexaisearch.cloud.google.com/grounding-api-redirect/tie-b", "Tie B", "tieb.example"),
            ("https://vertexaisearch.cloud.google.com/grounding-api-redirect/fourth", "Fourth", "fourth.example"),
        ],
        # Support referencing index 2 twice counts only ONCE for that support.
        support_indices=[[2, 2], [2], [1], [3], [4]],
        rendered_html='<div class="chip">Suggestions</div>',
    )

    sources, html = extract_sources_from_grounding([meta])

    assert [s.title for s in sources] == ["Top", "Tie A", "Tie B"]
    assert [s.url for s in sources] == [
        "https://vertexaisearch.cloud.google.com/grounding-api-redirect/top",
        "https://vertexaisearch.cloud.google.com/grounding-api-redirect/tie-a",
        "https://vertexaisearch.cloud.google.com/grounding-api-redirect/tie-b",
    ]
    assert html == '<div class="chip">Suggestions</div>'


def test_extract_sources_dedupes_by_domain_then_title_then_url_and_filters_https():
    meta = SimpleNamespace(
        grounding_chunks=[
            SimpleNamespace(web=SimpleNamespace(uri="http://insecure.example/a", title="Insecure", domain="insecure.example")),
            SimpleNamespace(web=SimpleNamespace(uri="javascript:alert(1)", title="JS", domain="js.example")),
            SimpleNamespace(web=SimpleNamespace(uri="https:///no-host", title="NoHost", domain="")),
            SimpleNamespace(web=SimpleNamespace(uri="https://example.com/1", title="First Title", domain="Example.COM")),
            SimpleNamespace(web=SimpleNamespace(uri="https://example.com/2", title="Second Title", domain="example.com")),
            SimpleNamespace(web=SimpleNamespace(uri="https://nodomain.example/a", title="Nutrition Facts", domain=None)),
            SimpleNamespace(web=SimpleNamespace(uri="https://nodomain.example/b", title="nutrition facts", domain="")),
            SimpleNamespace(web=SimpleNamespace(uri="https://bare.example/path", title="", domain="")),
            SimpleNamespace(web=SimpleNamespace(uri="https://bare.example/path", title=None, domain=None)),
            SimpleNamespace(web=SimpleNamespace(uri="https://domainonly.example/x", title="   ", domain="domainonly.example")),
        ],
        grounding_supports=[
            SimpleNamespace(grounding_chunk_indices=[3]),
            SimpleNamespace(grounding_chunk_indices=[5]),
            SimpleNamespace(grounding_chunk_indices=[7]),
        ],
        search_entry_point=None,
    )

    sources, html = extract_sources_from_grounding([meta])

    assert sources == [
        EstimateSource(title="First Title", url="https://example.com/1"),
        EstimateSource(title="Nutrition Facts", url="https://nodomain.example/a"),
        EstimateSource(title="Web source", url="https://bare.example/path"),
    ]
    assert html is None

    # Check domain fallback title when title is blank and under cap.
    domain_only_meta = SimpleNamespace(
        grounding_chunks=[
            SimpleNamespace(web=SimpleNamespace(uri="https://usda.gov/food", title="  ", domain="usda.gov")),
        ],
        grounding_supports=[],
        search_entry_point=None,
    )
    domain_sources, _ = extract_sources_from_grounding([domain_only_meta])
    assert domain_sources == [EstimateSource(title="usda.gov", url="https://usda.gov/food")]


def test_extract_sources_handles_malformed_metadata_without_raising():
    malformed = [
        None,
        "not-an-object",
        SimpleNamespace(
            grounding_chunks="not-a-list",
            grounding_supports=123,
            search_entry_point="bad",
        ),
        SimpleNamespace(
            grounding_chunks=[
                None,
                SimpleNamespace(web=None),
                SimpleNamespace(web=SimpleNamespace(uri="https://[bad-ipv6", title="Bad", domain="bad")),
                SimpleNamespace(web=SimpleNamespace(uri="https://ok.example/a", title="OK", domain="ok.example")),
            ],
            grounding_supports=[
                None,
                SimpleNamespace(grounding_chunk_indices="bad"),
                SimpleNamespace(grounding_chunk_indices=[True, -1, 99, "0", 3]),
            ],
            search_entry_point=SimpleNamespace(rendered_content=""),
        ),
    ]

    sources, html = extract_sources_from_grounding(malformed)
    assert sources == [EstimateSource(title="OK", url="https://ok.example/a")]
    assert html is None
    assert extract_sources_from_grounding(None) == ([], None)
    assert extract_sources_from_grounding("bad") == ([], None)


# --- Real ADK Runner / AgentTool flow with fake BaseLlm ---

@pytest.mark.asyncio
async def test_adk_flow_propagates_grounding_from_non_final_event_and_sends_text_and_image(monkeypatch):
    import google.genai as genai_pkg

    def _forbid_client(*args, **kwargs):
        raise AssertionError("genai.Client must not be constructed when models are injected")

    monkeypatch.setattr(genai_pkg, "Client", _forbid_client)

    redirect_url = "https://vertexaisearch.cloud.google.com/grounding-api-redirect/abc123"
    suggestions = '<style>.chip{}</style><div>Search suggestions</div>'
    grounding = _make_sample_grounding(
        chunks=[
            (redirect_url, "USDA FoodData", "fdc.nal.usda.gov"),
            ("https://example.org/eggs", "Egg Nutrition", "example.org"),
        ],
        support_indices=[[0], [0], [1]],
        rendered_html=suggestions,
    )

    search_model = FakeLlm(
        model="gemini-2.5-flash-lite",
        script=[
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[types.Part.from_text(text="2 boiled eggs: 155 kcal, 13g protein, 1g carbs, 11g fat.")],
                ),
                grounding_metadata=grounding,
            )
        ],
    )
    main_model = FakeLlm(
        model="gemini-3.5-flash-lite",
        script=[
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[
                        types.Part(
                            function_call=types.FunctionCall(
                                name="google_search_agent",
                                args={"request": "2 large boiled eggs"},
                            )
                        )
                    ],
                )
            ),
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[
                        types.Part(
                            function_call=types.FunctionCall(
                                name="set_model_response",
                                args={
                                    "dishes": [
                                        {
                                            "name": "Boiled eggs",
                                            "calories": 155,
                                            "protein_g": 13.0,
                                            "carbs_g": 1.1,
                                            "fat_g": 10.6,
                                        }
                                    ],
                                    "confidence": "high",
                                },
                            )
                        )
                    ],
                )
            ),
        ],
    )

    estimator = MealSearchEstimator(
        api_key=None,
        main_model=main_model,
        search_model=search_model,
    )
    jpeg_bytes = _make_jpeg((0xE0, b"JFIF\x00"))
    result = await estimator.estimate(
        text="two boiled eggs",
        image=ImageInput(data=jpeg_bytes, mime_type="image/jpeg"),
    )

    # Main model received both image bytes and text on the first turn.
    first_user_parts = [
        part
        for content in main_model.requests[0].contents
        if content.role == "user"
        for part in (content.parts or [])
    ]
    assert any(p.text == "two boiled eggs" for p in first_user_parts)
    assert any(
        p.inline_data is not None
        and p.inline_data.data == jpeg_bytes
        and p.inline_data.mime_type == "image/jpeg"
        for p in first_user_parts
    )

    # Search agent was called once with the request listing the food.
    assert len(search_model.requests) == 1
    search_user_parts = [
        part
        for content in search_model.requests[0].contents
        if content.role == "user"
        for part in (content.parts or [])
    ]
    assert any(p.text == "2 large boiled eggs" for p in search_user_parts)

    # Grounding metadata propagated through AgentTool onto the non-final set_model_response event.
    assert result.source == MealSource.PHOTO
    assert result.confidence == "high"
    assert result.total == EstimatedTotals(
        calories=155,
        protein_g=13.0,
        carbs_g=1.1,
        fat_g=10.6,
    )
    assert result.sources == [
        EstimateSource(title="USDA FoodData", url=redirect_url),
        EstimateSource(title="Egg Nutrition", url="https://example.org/eggs"),
    ]
    assert result.search_suggestions_html == suggestions


@pytest.mark.asyncio
async def test_adk_flow_success_without_grounding_returns_empty_sources():
    search_model = FakeLlm(
        model="gemini-2.5-flash-lite",
        script=[
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[types.Part.from_text(text="Oatmeal: 150 kcal, 5g protein, 27g carbs, 3g fat.")],
                ),
                grounding_metadata=None,
            )
        ],
    )
    main_model = FakeLlm(
        model="gemini-3.5-flash-lite",
        script=[
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[
                        types.Part(
                            function_call=types.FunctionCall(
                                name="google_search_agent",
                                args={"request": "1 bowl oatmeal"},
                            )
                        )
                    ],
                )
            ),
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[
                        types.Part(
                            function_call=types.FunctionCall(
                                name="set_model_response",
                                args={
                                    "dishes": [
                                        {
                                            "name": "Oatmeal",
                                            "calories": 150,
                                            "protein_g": 5.0,
                                            "carbs_g": 27.0,
                                            "fat_g": 3.0,
                                        }
                                    ],
                                    "confidence": "medium",
                                },
                            )
                        )
                    ],
                )
            ),
        ],
    )

    estimator = MealSearchEstimator(main_model=main_model, search_model=search_model)
    fallback = StubFallbackProvider()
    result, path = await estimate_meal_with_fallback(
        search_estimator=estimator,
        provider=fallback,
        text="oatmeal",
        image=None,
    )

    assert path == "search"
    assert result.sources == []
    assert result.search_suggestions_html is None
    assert fallback.calls == []


@pytest.mark.asyncio
async def test_adk_flow_no_food_raises_without_searching_or_falling_back(client):
    search_model = FakeLlm(model="gemini-2.5-flash-lite", script=[])
    main_model = FakeLlm(
        model="gemini-3.5-flash-lite",
        script=[
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[
                        types.Part(
                            function_call=types.FunctionCall(
                                name="set_model_response",
                                args={"dishes": [], "confidence": "low"},
                            )
                        )
                    ],
                )
            ),
        ],
    )
    estimator = MealSearchEstimator(main_model=main_model, search_model=search_model)
    fallback = StubFallbackProvider()
    limiter = EstimateRateLimiter(
        per_minute=6,
        daily_cap=30,
        clock=lambda: datetime(2026, 12, 14, 12, 0, tzinfo=timezone.utc),
    )

    app.dependency_overrides[get_ai_provider] = lambda: fallback
    app.dependency_overrides[get_meal_search_estimator] = lambda: estimator
    app.dependency_overrides[get_estimate_rate_limiter] = lambda: limiter
    try:
        res = await client.post("/api/meals/estimate", json={"text": "empty desk"})
        assert res.status_code == 422
        assert res.json()["detail"] == "We couldn't find any food in that. Try another photo or type what you ate."
        assert len(search_model.requests) == 0
        assert len(fallback.calls) == 0
    finally:
        app.dependency_overrides.pop(get_ai_provider, None)
        app.dependency_overrides.pop(get_meal_search_estimator, None)
        app.dependency_overrides.pop(get_estimate_rate_limiter, None)


# --- Fallback causes & cancellation ---

@pytest.mark.asyncio
async def test_fallback_on_exception_timeout_invalid_output_and_missing_output(monkeypatch):
    fallback = StubFallbackProvider()

    # 1. Exception from ADK flow
    class RaisingEstimator:
        async def estimate(self, *, text, image):
            raise RuntimeError("429 quota exceeded SECRET_ERR_MSG")

    res_err, path_err = await estimate_meal_with_fallback(
        search_estimator=RaisingEstimator(),
        provider=fallback,
        text="pasta",
        image=None,
    )
    assert path_err == "fallback"
    assert res_err.sources == []
    assert res_err.search_suggestions_html is None
    assert len(fallback.calls) == 1

    # 2. Timeout (patch constant)
    monkeypatch.setattr(meal_search_estimate, "SEARCH_ESTIMATE_TIMEOUT_SECONDS", 0.02)

    class SlowEstimator:
        async def estimate(self, *, text, image):
            await asyncio.sleep(0.2)
            return _sample_response()

    res_to, path_to = await estimate_meal_with_fallback(
        search_estimator=SlowEstimator(),
        provider=fallback,
        text="pasta",
        image=None,
    )
    assert path_to == "fallback"
    assert res_to.sources == []
    assert res_to.search_suggestions_html is None
    assert len(fallback.calls) == 2

    # 3. Invalid output (out-of-bounds calories from real ADK flow)
    invalid_main = FakeLlm(
        model="gemini-3.5-flash-lite",
        script=[
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[
                        types.Part(
                            function_call=types.FunctionCall(
                                name="set_model_response",
                                args={
                                    "dishes": [
                                        {
                                            "name": "Huge meal",
                                            "calories": 9999,
                                            "protein_g": 10.0,
                                            "carbs_g": 10.0,
                                            "fat_g": 10.0,
                                        }
                                    ],
                                    "confidence": "low",
                                },
                            )
                        )
                    ],
                )
            ),
        ],
    )
    invalid_estimator = MealSearchEstimator(
        main_model=invalid_main,
        search_model=FakeLlm(model="gemini-2.5-flash-lite"),
    )
    res_inv, path_inv = await estimate_meal_with_fallback(
        search_estimator=invalid_estimator,
        provider=fallback,
        text="pasta",
        image=None,
    )
    assert path_inv == "fallback"
    assert res_inv.sources == []
    assert len(fallback.calls) == 3

    # 4. Missing output (model returns blank text without calling set_model_response)
    missing_main = FakeLlm(
        model="gemini-3.5-flash-lite",
        script=[
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[types.Part.from_text(text="   ")],
                )
            )
        ],
    )
    missing_estimator = MealSearchEstimator(
        main_model=missing_main,
        search_model=FakeLlm(model="gemini-2.5-flash-lite"),
    )
    res_miss, path_miss = await estimate_meal_with_fallback(
        search_estimator=missing_estimator,
        provider=fallback,
        text="pasta",
        image=None,
    )
    assert path_miss == "fallback"
    assert res_miss.sources == []
    assert len(fallback.calls) == 4


@pytest.mark.asyncio
async def test_cancelled_error_propagates_without_fallback():
    fallback = StubFallbackProvider()

    class CancellingEstimator:
        async def estimate(self, *, text, image):
            raise asyncio.CancelledError()

    with pytest.raises(asyncio.CancelledError):
        await estimate_meal_with_fallback(
            search_estimator=CancellingEstimator(),
            provider=fallback,
            text="soup",
            image=None,
        )
    assert fallback.calls == []


# --- Endpoint integration, rate limiting, and log privacy ---

@pytest.mark.asyncio
async def test_endpoint_text_and_photo_returns_sources_and_logs_safely(client, caplog):
    secret_text = "SECRET_MEAL_TEXT_111"
    secret_query = "SECRET_SEARCH_QUERY_222"
    secret_dish = "SECRET_DISH_NAME_333"
    secret_url = "https://vertexaisearch.cloud.google.com/grounding-api-redirect/SECRET_URL_444"
    secret_title = "SECRET_SOURCE_TITLE_555"
    suggestions = '<div id="SECRET_SUGGESTION_666">Search chips</div>'

    search_model = FakeLlm(
        model="gemini-2.5-flash-lite",
        script=[
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[types.Part.from_text(text="nutrition facts")],
                ),
                grounding_metadata=_make_sample_grounding(
                    chunks=[(secret_url, secret_title, "secret.example")],
                    support_indices=[[0]],
                    rendered_html=suggestions,
                ),
            )
        ],
    )
    main_model = FakeLlm(
        model="gemini-3.5-flash-lite",
        script=[
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[
                        types.Part(
                            function_call=types.FunctionCall(
                                name="google_search_agent",
                                args={"request": secret_query},
                            )
                        )
                    ],
                )
            ),
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[
                        types.Part(
                            function_call=types.FunctionCall(
                                name="set_model_response",
                                args={
                                    "dishes": [
                                        {
                                            "name": secret_dish,
                                            "calories": 480,
                                            "protein_g": 38.0,
                                            "carbs_g": 42.0,
                                            "fat_g": 16.0,
                                        }
                                    ],
                                    "confidence": "high",
                                },
                            )
                        )
                    ],
                )
            ),
        ],
    )
    estimator = MealSearchEstimator(main_model=main_model, search_model=search_model)
    fallback = StubFallbackProvider()
    limiter = EstimateRateLimiter(
        per_minute=6,
        daily_cap=30,
        clock=lambda: datetime(2026, 12, 14, 12, 0, tzinfo=timezone.utc),
    )
    png_bytes = _make_png()
    b64 = base64.b64encode(png_bytes).decode()

    app.dependency_overrides[get_ai_provider] = lambda: fallback
    app.dependency_overrides[get_meal_search_estimator] = lambda: estimator
    app.dependency_overrides[get_estimate_rate_limiter] = lambda: limiter
    try:
        with caplog.at_level(logging.DEBUG):
            res = await client.post(
                "/api/meals/estimate",
                json={
                    "text": secret_text,
                    "image_base64": b64,
                    "mime_type": "image/png",
                },
            )
        assert res.status_code == 200
        body = res.json()
        assert body["source"] == "photo"
        assert body["sources"] == [{"title": secret_title, "url": secret_url}]
        assert body["search_suggestions_html"] == suggestions
        assert len(fallback.calls) == 0

        assert "path=search" in caplog.text
        assert "sources=1" in caplog.text
        for secret in (secret_text, secret_query, secret_dish, secret_url, secret_title, b64, "SECRET_SUGGESTION_666"):
            assert secret not in caplog.text
    finally:
        app.dependency_overrides.pop(get_ai_provider, None)
        app.dependency_overrides.pop(get_meal_search_estimator, None)
        app.dependency_overrides.pop(get_estimate_rate_limiter, None)


@pytest.mark.asyncio
async def test_endpoint_fallback_reserves_rate_limit_once_and_does_not_log_exception_message(client, caplog):
    secret_text = "SECRET_FALLBACK_TEXT_777"
    secret_exc = "SECRET_EXC_CONTENT_888"

    class SecretRaisingEstimator:
        async def estimate(self, *, text, image):
            raise RuntimeError(f"{secret_exc} {secret_text}")

    fallback = StubFallbackProvider()
    limiter = EstimateRateLimiter(
        per_minute=2,
        daily_cap=2,
        clock=lambda: datetime(2026, 12, 14, 12, 0, tzinfo=timezone.utc),
    )

    app.dependency_overrides[get_ai_provider] = lambda: fallback
    app.dependency_overrides[get_meal_search_estimator] = lambda: SecretRaisingEstimator()
    app.dependency_overrides[get_estimate_rate_limiter] = lambda: limiter
    try:
        with caplog.at_level(logging.DEBUG):
            r1 = await client.post("/api/meals/estimate", json={"text": secret_text})
        assert r1.status_code == 200
        assert r1.json()["sources"] == []
        assert r1.json()["search_suggestions_html"] is None
        assert len(fallback.calls) == 1
        assert "path=fallback" in caplog.text
        assert "sources=0" in caplog.text
        assert "error_type=RuntimeError" in caplog.text
        assert secret_text not in caplog.text
        assert secret_exc not in caplog.text

        # Only 1 of the 2 daily reservations was consumed despite search + fallback.
        r2 = await client.post("/api/meals/estimate", json={"text": "second meal"})
        assert r2.status_code == 200
        r3 = await client.post("/api/meals/estimate", json={"text": "third meal"})
        assert r3.status_code == 429
    finally:
        app.dependency_overrides.pop(get_ai_provider, None)
        app.dependency_overrides.pop(get_meal_search_estimator, None)
        app.dependency_overrides.pop(get_estimate_rate_limiter, None)


def test_grounding_deduplication_and_per_metadata_support_indexing():
    first = _make_sample_grounding(
        chunks=[
            ("https://first.example/zero", "First Zero", "first-zero.example"),
            ("https://first.example/one", "First One", "first-one.example"),
        ],
        support_indices=[[1]],
    )
    second = _make_sample_grounding(
        chunks=[
            ("https://second.example/zero", "Second Zero", "second-zero.example"),
        ],
        support_indices=[[0], [0]],
    )

    seen: list[object] = []
    _append_unique_grounding(seen, first)
    _append_unique_grounding(seen, first)  # exact same object
    _append_unique_grounding(seen, first.model_copy(deep=True))  # equal copy
    _append_unique_grounding(seen, second)
    assert len(seen) == 2

    sources, html = extract_sources_from_grounding(seen)
    assert [s.title for s in sources] == ["Second Zero", "First One", "First Zero"]
    assert html is None


@pytest.mark.asyncio
async def test_real_adk_exception_does_not_leak_content_to_logs(caplog):
    secret_text = "SECRET_ADK_MEAL_901"
    secret_exc = "SECRET_ADK_TRACEBACK_902"

    failing_main = FakeLlm(
        model="gemini-3.5-flash-lite",
        script=[RuntimeError(f"{secret_exc} {secret_text}")],
    )
    estimator = MealSearchEstimator(
        main_model=failing_main,
        search_model=FakeLlm(model="gemini-2.5-flash-lite"),
    )
    fallback = StubFallbackProvider()

    with caplog.at_level(logging.DEBUG):
        result, path = await estimate_meal_with_fallback(
            search_estimator=estimator,
            provider=fallback,
            text=secret_text,
            image=None,
        )

    assert path == "fallback"
    assert result.sources == []
    assert "error_type=RuntimeError" in caplog.text
    assert secret_text not in caplog.text
    assert secret_exc not in caplog.text


@pytest.mark.asyncio
async def test_search_quota_error_inside_the_adk_flow_falls_back():
    main_model = FakeLlm(
        model="gemini-3.5-flash-lite",
        script=[
            LlmResponse(
                content=types.Content(
                    role="model",
                    parts=[
                        types.Part(
                            function_call=types.FunctionCall(
                                name="google_search_agent", args={"request": "1 egg"}
                            )
                        )
                    ],
                )
            )
        ],
    )
    quota = ClientError(429, {"error": {"code": 429, "status": "RESOURCE_EXHAUSTED"}})
    search_model = FakeLlm(model="gemini-2.5-flash-lite", script=[quota])
    fallback = StubFallbackProvider()

    result, path = await estimate_meal_with_fallback(
        search_estimator=MealSearchEstimator(main_model=main_model, search_model=search_model),
        provider=fallback,
        text="egg",
        image=None,
    )

    assert path == "fallback"
    assert result.sources == []
    assert len(fallback.calls) == 1


# --- Model choice and backups ---

class FixedRouter:
    def __init__(self, is_complex: bool) -> None:
        self._route = MealRoute(is_complex=is_complex, score=2.0 if is_complex else 0.0)

    async def route(self, *, text, image) -> MealRoute:
        return self._route


def _call(name: str, args: dict) -> LlmResponse:
    call = types.Part(function_call=types.FunctionCall(name=name, args=args))
    return LlmResponse(content=types.Content(role="model", parts=[call]))


_ONE_EGG = {
    "dishes": [{"name": "Egg", "calories": 78, "protein_g": 6.0, "carbs_g": 0.6, "fat_g": 5.0}],
    "confidence": "high",
}


def _fake_gemini(monkeypatch, scripts: dict[str, list]) -> list[str]:
    """Replace ADK's Gemini with scripted models and return the order they are called in."""
    calls: list[str] = []

    @functools.cache  # A retry continues the same script.
    def build(*, model: str, client) -> FakeLlm:
        script = [functools.partial(_play, calls, model, item) for item in scripts.get(model, [])]
        return FakeLlm(model=model, script=script)

    # Swap only the estimator's reference: ADK type-checks against the real class.
    modules = dataclasses.replace(meal_search_estimate._load_adk(), Gemini=build)
    monkeypatch.setattr(meal_search_estimate, "_load_adk", lambda: modules)
    return calls


def _play(calls: list[str], model: str, item: Any, request: Any) -> LlmResponse:
    calls.append(model)
    if isinstance(item, Exception):
        raise item
    return item


@pytest.mark.asyncio
@pytest.mark.parametrize(
    ("is_complex", "level"),
    [(False, types.ThinkingLevel.LOW), (True, types.ThinkingLevel.MEDIUM)],
)
async def test_complex_meals_get_more_thinking_from_the_same_model(is_complex, level):
    levels: list[types.ThinkingLevel] = []

    def finish(request) -> LlmResponse:
        levels.append(request.config.thinking_config.thinking_level)
        return _call("set_model_response", _ONE_EGG)

    main = FakeLlm(model="gemini-3.5-flash-lite", script=[finish])
    estimator = MealSearchEstimator(
        router=FixedRouter(is_complex),
        main_model=main,
        search_model=FakeLlm(model="gemini-2.5-flash-lite"),
    )
    await estimator.estimate(text="egg", image=None)
    assert levels == [level]


@pytest.mark.asyncio
async def test_only_one_search_runs_and_then_the_model_must_answer():
    two_searches = LlmResponse(
        content=types.Content(
            role="model",
            parts=[
                types.Part(
                    function_call=types.FunctionCall(
                        name="google_search_agent", args={"request": food}
                    )
                )
                for food in ("rajma", "roti")
            ],
        )
    )
    found = LlmResponse(content=types.Content(role="model", parts=[types.Part(text="78 kcal")]))
    main = FakeLlm(
        model="gemini-3.5-flash-lite",
        script=[two_searches, _call("set_model_response", _ONE_EGG)],
    )
    search = FakeLlm(model="gemini-2.5-flash-lite", script=[found, found])

    await MealSearchEstimator(main_model=main, search_model=search).estimate(
        text="rajma", image=None
    )

    assert len(search.requests) == 1
    first, second = main.requests
    assert first.config.tool_config is None
    forced = second.config.tool_config.function_calling_config
    assert forced.mode == types.FunctionCallingConfigMode.ANY
    assert forced.allowed_function_names == ["set_model_response"]
    # The forced tool has to exist under exactly this name.
    declared = [d.name for t in second.config.tools for d in t.function_declarations or []]
    assert "set_model_response" in declared


@pytest.mark.asyncio
async def test_backup_model_finishes_when_the_main_model_fails(monkeypatch):
    calls = _fake_gemini(
        monkeypatch,
        {
            "gemini-3.5-flash-lite": [RuntimeError("down"), RuntimeError("down")],
            "gemini-helium": [_call("set_model_response", _ONE_EGG)],
        },
    )
    result = await MealSearchEstimator(api_key="k").estimate(text="egg", image=None)
    assert result.total.calories == 78
    assert calls == ["gemini-3.5-flash-lite", "gemini-3.5-flash-lite", "gemini-helium"]


@pytest.mark.asyncio
async def test_gemma_searches_when_the_first_search_model_is_out_of_requests(monkeypatch):
    grounding = _make_sample_grounding(chunks=[("https://usda.gov/egg", "USDA", "usda.gov")])
    calls = _fake_gemini(
        monkeypatch,
        {
            "gemini-3.5-flash-lite": [
                _call("google_search_agent", {"request": "egg"}),
                _call("set_model_response", _ONE_EGG),
            ],
            "gemini-2.5-flash-lite": [ClientError(429, {"error": {"code": 429}})],
            "gemma-4-26b-a4b-it": [
                LlmResponse(
                    content=types.Content(role="model", parts=[types.Part(text="78 kcal")]),
                    grounding_metadata=grounding,
                )
            ],
        },
    )
    result = await MealSearchEstimator(api_key="k").estimate(text="egg", image=None)
    assert [s.title for s in result.sources] == ["USDA"]
    assert calls[1:3] == ["gemini-2.5-flash-lite", "gemma-4-26b-a4b-it"]


@pytest.mark.asyncio
async def test_estimate_still_finishes_when_no_search_model_works(monkeypatch):
    calls = _fake_gemini(
        monkeypatch,
        {
            "gemini-3.5-flash-lite": [
                _call("google_search_agent", {"request": "egg"}),
                _call("set_model_response", _ONE_EGG),
            ],
            "gemini-2.5-flash-lite": [RuntimeError("down"), RuntimeError("down")],
            "gemma-4-26b-a4b-it": [RuntimeError("busy"), RuntimeError("busy")],
        },
    )
    fallback = StubFallbackProvider()
    result, path = await estimate_meal_with_fallback(
        search_estimator=MealSearchEstimator(api_key="k"),
        provider=fallback,
        text="egg",
        image=None,
    )
    assert (path, result.total.calories, result.sources) == ("search", 78, [])
    assert fallback.calls == []
    assert calls == [
        "gemini-3.5-flash-lite",
        "gemini-2.5-flash-lite",
        "gemini-2.5-flash-lite",
        "gemma-4-26b-a4b-it",
        "gemma-4-26b-a4b-it",
        "gemini-3.5-flash-lite",
    ]


@pytest.mark.asyncio
async def test_backup_provider_is_tried_when_the_first_direct_request_fails():
    failing = StubFallbackProvider(error=AIUnavailable("down"))
    backup = StubFallbackProvider()
    result, path = await estimate_meal_with_fallback(
        search_estimator=None, provider=failing, backup_provider=backup, text="egg", image=None
    )
    assert (path, result.total.calories) == ("fallback", 410)
    assert len(failing.calls) == len(backup.calls) == 1

    with pytest.raises(AIUnavailable):
        await estimate_meal_with_fallback(
            search_estimator=None, provider=failing, backup_provider=failing, text="egg", image=None
        )


@pytest.mark.asyncio
async def test_no_food_does_not_ask_the_backup_provider():
    empty = StubFallbackProvider({"dishes": [], "confidence": "low"})
    backup = StubFallbackProvider()
    with pytest.raises(NoFoodFoundError):
        await estimate_meal_with_fallback(
            search_estimator=None, provider=empty, backup_provider=backup, text="a chair", image=None
        )
    assert backup.calls == []


@pytest.mark.asyncio
async def test_a_hanging_provider_leaves_time_for_the_backup(monkeypatch):
    class HangingProvider(StubFallbackProvider):
        async def generate_json(self, **kwargs) -> dict:
            await asyncio.sleep(30)
            raise AssertionError("should have been cut off")

    monkeypatch.setattr(meal_search_estimate, "ESTIMATE_BUDGET_SECONDS", 7.0)
    result, path = await asyncio.wait_for(
        estimate_meal_with_fallback(
            search_estimator=None,
            provider=HangingProvider(),
            backup_provider=StubFallbackProvider(),
            text="egg",
            image=None,
        ),
        timeout=5,
    )
    assert (path, result.total.calories) == ("fallback", 410)


# --- Lazy import check ---

def test_importing_backend_main_does_not_import_google_adk():
    env = os.environ.copy()
    env.setdefault("SUPABASE_URL", "https://fake.supabase.co")
    env.setdefault("SUPABASE_KEY", "fake-anon-key")
    env.setdefault("SUPABASE_JWT_SECRET", "fake-jwt-secret-at-least-32-characters-long")
    repo_root = str(Path(__file__).resolve().parents[2])

    code = (
        "import sys, backend.main; "
        "adk = [m for m in sys.modules if m == 'google.adk' or m.startswith('google.adk.')]; "
        "genai = [m for m in sys.modules if m == 'google.genai' or m.startswith('google.genai.')]; "
        "assert not adk, f'Unexpected ADK import: {adk}'; "
        "assert not genai, f'Unexpected genai import: {genai}'"
    )
    proc = subprocess.run(
        [sys.executable, "-c", code],
        cwd=repo_root,
        env=env,
        capture_output=True,
        text=True,
    )
    assert proc.returncode == 0, proc.stdout + proc.stderr
