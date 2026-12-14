import base64
from datetime import datetime, timedelta, timezone
import json
import logging
import struct
import threading
import zlib

import httpx
from httpx import ASGITransport, AsyncClient
import pytest

from backend.main import app
from backend.routers.meals import get_ai_provider, get_estimate_rate_limiter
from backend.services.ai.gemini import GEMINI_INTERACTIONS_URL, GeminiProvider
from backend.services.ai.meal_estimate import strip_image_metadata
from backend.services.ai.provider import AIUnavailable, ImageInput
from backend.services.ai.rate_limit import EstimateRateLimiter
from backend.tests.fakes import FakeQuery, FakeResponse


def _make_jpeg(*segments: tuple[int, bytes]) -> bytes:
    """Build a minimal valid JPEG with SOI, custom segments, a minimal SOS, and EOI."""
    parts = [b"\xff\xd8"]
    for marker, payload in segments:
        parts.append(bytes([0xFF, marker]) + struct.pack(">H", len(payload) + 2) + payload)
    # Minimal SOS segment (header length 4 + 2 bytes entropy data) followed by EOI
    parts.append(b"\xff\xda\x00\x04\x01\x00\x11\x22\xff\xd9")
    return b"".join(parts)


def _make_png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)


def _make_png(*extra_chunks: tuple[bytes, bytes]) -> bytes:
    """Build a minimal valid PNG with IHDR, custom chunks, IDAT, and IEND."""
    ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
    idat_data = zlib.compress(b"\x00\xff\x00\x00")
    chunks = [_make_png_chunk(b"IHDR", ihdr_data)]
    for ctype, cdata in extra_chunks:
        chunks.append(_make_png_chunk(ctype, cdata))
    chunks.append(_make_png_chunk(b"IDAT", idat_data))
    chunks.append(_make_png_chunk(b"IEND", b""))
    return b"\x89PNG\r\n\x1a\n" + b"".join(chunks)


class StubAIProvider:
    def __init__(
        self,
        response: dict | None = None,
        *,
        error: Exception | None = None,
        configured: bool = True,
    ):
        self.response = response or {
            "dishes": [
                {
                    "name": "Chicken bowl",
                    "calories": 520,
                    "protein_g": 42.0,
                    "carbs_g": 55.0,
                    "fat_g": 14.0,
                }
            ],
            "confidence": "medium",
        }
        self.error = error
        self.is_configured = configured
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


@pytest.fixture
def ai_stub():
    return StubAIProvider()


@pytest.fixture
def clock_state():
    return {"now": datetime(2026, 12, 14, 12, 0, tzinfo=timezone.utc)}


@pytest.fixture
def estimate_overrides(ai_stub, clock_state):
    limiter = EstimateRateLimiter(
        per_minute=6,
        daily_cap=30,
        clock=lambda: clock_state["now"],
    )
    app.dependency_overrides[get_ai_provider] = lambda: ai_stub
    app.dependency_overrides[get_estimate_rate_limiter] = lambda: limiter
    yield limiter
    app.dependency_overrides.pop(get_ai_provider, None)
    app.dependency_overrides.pop(get_estimate_rate_limiter, None)


# --- Auth ---

@pytest.mark.asyncio
async def test_estimate_requires_auth_401():
    saved = dict(app.dependency_overrides)
    app.dependency_overrides.clear()
    try:
        transport = ASGITransport(app=app)
        async with AsyncClient(transport=transport, base_url="http://test") as anon:
            res = await anon.post("/api/meals/estimate", json={"text": "Chicken salad"})
        assert res.status_code == 401
        assert res.json()["detail"] == "Not signed in."
    finally:
        app.dependency_overrides.update(saved)


# --- Input validation & privacy ---

@pytest.mark.asyncio
@pytest.mark.parametrize(
    "body",
    [
        {},
        {"text": None, "image_base64": None, "mime_type": None},
        {"text": "", "image_base64": None, "mime_type": None},
        {"text": "   \n\t ", "image_base64": None, "mime_type": None},
        {"text": "x" * 301, "image_base64": None, "mime_type": None},
        {"text": "chicken", "image_base64": None, "mime_type": "image/jpeg"},
        {"text": 123},
    ],
)
async def test_estimate_rejects_bad_text_or_empty_input_422(
    client, estimate_overrides, ai_stub, body
):
    res = await client.post("/api/meals/estimate", json=body)
    assert res.status_code == 422
    assert len(ai_stub.calls) == 0


@pytest.mark.asyncio
async def test_estimate_bad_image_never_echoes_or_logs_image_data(
    client, estimate_overrides, ai_stub, caplog
):
    secret_marker = "SECRET_IMAGE_PAYLOAD_DO_NOT_ECHO"
    png_bytes = _make_png()
    jpeg_bytes = _make_jpeg((0xE0, b"JFIF\x00"))
    bad_cases = [
        # Wrong mime_type
        {"image_base64": base64.b64encode(jpeg_bytes).decode(), "mime_type": "image/gif"},
        # Empty base64
        {"image_base64": "", "mime_type": "image/jpeg"},
        # Over encoded length limit (> 2_000_000 chars)
        {"image_base64": ("A" * 2_000_004) + secret_marker, "mime_type": "image/jpeg"},
        # Invalid base64
        {"image_base64": f"!!!{secret_marker}!!!", "mime_type": "image/jpeg"},
        # Valid base64 but non-JSON-image bytes (magic mismatch)
        {
            "image_base64": base64.b64encode(secret_marker.encode()).decode(),
            "mime_type": "image/jpeg",
        },
        # PNG bytes labelled as JPEG
        {"image_base64": base64.b64encode(png_bytes).decode(), "mime_type": "image/jpeg"},
        # JPEG bytes labelled as PNG
        {"image_base64": base64.b64encode(jpeg_bytes).decode(), "mime_type": "image/png"},
        # Non-string image_base64
        {"image_base64": [secret_marker], "mime_type": "image/jpeg"},
    ]

    with caplog.at_level(logging.DEBUG):
        for body in bad_cases:
            res = await client.post("/api/meals/estimate", json=body)
            assert res.status_code == 422
            assert secret_marker not in res.text
            if isinstance(body.get("image_base64"), str) and len(body["image_base64"]) > 10:
                assert body["image_base64"] not in res.text
                assert body["image_base64"] not in caplog.text
            assert secret_marker not in caplog.text

    assert len(ai_stub.calls) == 0


@pytest.mark.asyncio
async def test_estimate_rejects_oversized_decoded_image_422(client, estimate_overrides, ai_stub):
    # 1,500,001 bytes starts with JPEG SOI+FF, valid base64 of <= 2,000,004? Wait: 1,500,001 -> 2,000,004 chars
    oversized = b"\xff\xd8\xff" + (b"\x00" * (1_500_001 - 3))
    b64 = base64.b64encode(oversized).decode()
    res = await client.post(
        "/api/meals/estimate",
        json={"image_base64": b64, "mime_type": "image/jpeg"},
    )
    assert res.status_code == 422
    assert len(ai_stub.calls) == 0


# --- Metadata stripping ---

def test_strip_jpeg_removes_app1_to_app15_and_com_preserves_picture():
    gps = b"GPS_FAKE_COORDS_37.7749_-122.4194"
    jpeg = _make_jpeg(
        (0xE0, b"JFIF\x00\x01\x01"),  # APP0 keep
        (0xE1, b"Exif\x00\x00" + gps),  # APP1 strip
        (0xE2, b"ICC_PROFILE_STRIP"),  # APP2 strip
        (0xEF, b"APP15_STRIP"),  # APP15 strip
        (0xFE, b"COMMENT_STRIP_" + gps),  # COM strip
        (0xDB, b"\x00" + b"\x10" * 64),  # DQT keep
    )
    cleaned = strip_image_metadata(jpeg, "image/jpeg")

    assert gps not in cleaned
    assert b"Exif" not in cleaned
    assert b"ICC_PROFILE_STRIP" not in cleaned
    assert b"APP15_STRIP" not in cleaned
    assert b"COMMENT_STRIP" not in cleaned
    assert b"JFIF" in cleaned
    assert b"\xff\xdb" in cleaned
    assert b"\xff\xda\x00\x04\x01\x00\x11\x22\xff\xd9" in cleaned


def test_strip_png_removes_exif_text_itxt_ztxt_time_preserves_picture():
    gps = b"GPS_FAKE_COORDS_PNG"
    png = _make_png(
        (b"eXIf", b"MM\x00*" + gps),
        (b"tEXt", b"Location\x00" + gps),
        (b"iTXt", b"Comment\x00\x00\x00\x00\x00" + gps),
        (b"zTXt", b"Raw\x00\x00" + zlib.compress(gps)),
        (b"tIME", b"\x07\xea\x0c\x0e\x0c\x00\x00"),
    )
    cleaned = strip_image_metadata(png, "image/png")

    assert gps not in cleaned
    for tag in (b"eXIf", b"tEXt", b"iTXt", b"zTXt", b"tIME"):
        assert tag not in cleaned
    assert b"IHDR" in cleaned
    assert b"IDAT" in cleaned
    assert b"IEND" in cleaned


@pytest.mark.asyncio
async def test_endpoint_strips_metadata_before_provider_and_refuses_corrupt_422(
    client, estimate_overrides, ai_stub
):
    gps = b"PRIVATE_GPS_MARKER_XYZ"
    jpeg = _make_jpeg((0xE0, b"JFIF\x00"), (0xE1, gps))
    res = await client.post(
        "/api/meals/estimate",
        json={"image_base64": base64.b64encode(jpeg).decode(), "mime_type": "image/jpeg"},
    )
    assert res.status_code == 200
    assert len(ai_stub.calls) == 1
    sent_image: ImageInput = ai_stub.calls[0]["image"]
    assert gps not in sent_image.data
    assert b"JFIF" in sent_image.data

    # Corrupt JPEG (truncated segment length)
    corrupt_jpeg = b"\xff\xd8\xff\xe1\x00\x50short"
    res_bad = await client.post(
        "/api/meals/estimate",
        json={"image_base64": base64.b64encode(corrupt_jpeg).decode(), "mime_type": "image/jpeg"},
    )
    assert res_bad.status_code == 422
    assert len(ai_stub.calls) == 1


# --- Estimate success, server summing, validation of AI output ---

@pytest.mark.asyncio
async def test_estimate_sums_dishes_on_server_and_sets_source(
    client, estimate_overrides, ai_stub
):
    ai_stub.response = {
        "dishes": [
            {
                "name": "  Grilled chicken  ",
                "calories": 320,
                "protein_g": 45.14,
                "carbs_g": 0.0,
                "fat_g": 8.26,
            },
            {
                "name": "Brown rice",
                "calories": 215,
                "protein_g": 4.56,
                "carbs_g": 45.2,
                "fat_g": 1.8,
            },
        ],
        "confidence": "high",
    }

    res_text = await client.post("/api/meals/estimate", json={"text": "  chicken and rice  "})
    assert res_text.status_code == 200
    body = res_text.json()
    assert body["source"] == "text"
    assert body["confidence"] == "high"
    assert len(body["dishes"]) == 2
    assert body["dishes"][0]["name"] == "Grilled chicken"
    assert body["total"] == {
        "calories": 535,
        "protein_g": 49.7,
        "carbs_g": 45.2,
        "fat_g": 10.1,
    }
    assert ai_stub.calls[0]["text"] == "chicken and rice"

    # Photo + text -> source is "photo"
    png = _make_png()
    res_photo = await client.post(
        "/api/meals/estimate",
        json={
            "text": "lunch plate",
            "image_base64": base64.b64encode(png).decode(),
            "mime_type": "image/png",
        },
    )
    assert res_photo.status_code == 200
    assert res_photo.json()["source"] == "photo"


@pytest.mark.asyncio
async def test_estimate_empty_dishes_returns_422_and_counts_against_quota(
    client, estimate_overrides, ai_stub
):
    ai_stub.response = {"dishes": [], "confidence": "low"}
    res = await client.post("/api/meals/estimate", json={"text": "an empty wooden table"})
    assert res.status_code == 422
    assert (
        res.json()["detail"]
        == "We couldn't find any food in that. Try another photo or type what you ate."
    )
    assert len(ai_stub.calls) == 1


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "bad_output",
    [
        {"dishes": [{"name": "x", "calories": 100, "protein_g": 1, "carbs_g": 1, "fat_g": 1}], "confidence": "certain"},
        {"dishes": [{"name": "   ", "calories": 100, "protein_g": 1, "carbs_g": 1, "fat_g": 1}], "confidence": "low"},
        {"dishes": [{"name": "x" * 101, "calories": 100, "protein_g": 1, "carbs_g": 1, "fat_g": 1}], "confidence": "low"},
        {"dishes": [{"name": "x", "calories": 100.5, "protein_g": 1, "carbs_g": 1, "fat_g": 1}], "confidence": "low"},
        {"dishes": [{"name": "x", "calories": 5001, "protein_g": 1, "carbs_g": 1, "fat_g": 1}], "confidence": "low"},
        {"dishes": [{"name": "x", "calories": 100, "protein_g": 1000.1, "carbs_g": 1, "fat_g": 1}], "confidence": "low"},
        # Summed total exceeds 5000 kcal even though each dish <= 5000
        {
            "dishes": [
                {"name": "Dish 1", "calories": 3000, "protein_g": 50, "carbs_g": 50, "fat_g": 50},
                {"name": "Dish 2", "calories": 2500, "protein_g": 50, "carbs_g": 50, "fat_g": 50},
            ],
            "confidence": "medium",
        },
        # More than 15 dishes
        {
            "dishes": [
                {"name": f"Dish {i}", "calories": 10, "protein_g": 1, "carbs_g": 1, "fat_g": 1}
                for i in range(16)
            ],
            "confidence": "low",
        },
    ],
)
async def test_estimate_bad_model_output_returns_503_no_clamping(
    client, estimate_overrides, ai_stub, bad_output
):
    ai_stub.response = bad_output
    res = await client.post("/api/meals/estimate", json={"text": "pizza"})
    assert res.status_code == 503
    assert (
        res.json()["detail"]
        == "Estimates aren't available right now. You can still type the numbers in."
    )


@pytest.mark.asyncio
async def test_estimate_unconfigured_key_returns_503_without_counting_quota(
    client, clock_state, ai_stub
):
    limiter = EstimateRateLimiter(
        per_minute=1,
        daily_cap=1,
        clock=lambda: clock_state["now"],
    )
    ai_stub.is_configured = False
    app.dependency_overrides[get_ai_provider] = lambda: ai_stub
    app.dependency_overrides[get_estimate_rate_limiter] = lambda: limiter
    try:
        res1 = await client.post("/api/meals/estimate", json={"text": "eggs"})
        assert res1.status_code == 503
        assert len(ai_stub.calls) == 0

        # Configure again -> the 1 allowed call was NOT consumed by the unconfigured refusal
        ai_stub.is_configured = True
        res2 = await client.post("/api/meals/estimate", json={"text": "eggs"})
        assert res2.status_code == 200
    finally:
        app.dependency_overrides.pop(get_ai_provider, None)
        app.dependency_overrides.pop(get_estimate_rate_limiter, None)


# --- Rate limiting ---

@pytest.mark.asyncio
async def test_estimate_rate_limits_per_user_and_local_day(
    client, fake_db, as_user, clock_state, ai_stub
):
    limiter = EstimateRateLimiter(
        per_minute=2,
        daily_cap=3,
        clock=lambda: clock_state["now"],
    )
    # user-a is in Pacific/Honolulu (UTC-10) -> at 2026-12-15 08:00 UTC it is still 2026-12-14 22:00 local!
    fake_db.tables["profiles"] = [
        {"id": "user-a", "timezone": "Pacific/Honolulu"},
    ]
    clock_state["now"] = datetime(2026, 12, 15, 8, 0, tzinfo=timezone.utc)

    app.dependency_overrides[get_ai_provider] = lambda: ai_stub
    app.dependency_overrides[get_estimate_rate_limiter] = lambda: limiter
    try:
        assert (await client.post("/api/meals/estimate", json={"text": "a"})).status_code == 200
        assert (await client.post("/api/meals/estimate", json={"text": "b"})).status_code == 200

        # 3rd in the same minute -> per-minute 429
        r_min = await client.post("/api/meals/estimate", json={"text": "c"})
        assert r_min.status_code == 429
        assert r_min.json()["detail"] == "That's a lot of estimates at once. Wait a minute and try again."

        # User B is completely independent
        as_user("user-b")
        assert (await client.post("/api/meals/estimate", json={"text": "b1"})).status_code == 200
        as_user("user-a")

        # Advance 61 seconds -> still same local day (22:01 in Honolulu), 3rd succeeds
        clock_state["now"] += timedelta(seconds=61)
        assert (await client.post("/api/meals/estimate", json={"text": "c"})).status_code == 200

        # Advance 2 minutes -> daily cap (3) hit even though minute window is clear
        clock_state["now"] += timedelta(minutes=2)
        r_day = await client.post("/api/meals/estimate", json={"text": "d"})
        assert r_day.status_code == 429
        assert (
            r_day.json()["detail"]
            == "You've used today's 3 estimates. You can still type the numbers in."
        )

        # Advance to 2026-12-15 10:05 UTC = 2026-12-15 00:05 Honolulu (crossed local midnight)
        clock_state["now"] = datetime(2026, 12, 15, 10, 5, tzinfo=timezone.utc)
        assert (await client.post("/api/meals/estimate", json={"text": "new day"})).status_code == 200
    finally:
        app.dependency_overrides.pop(get_ai_provider, None)
        app.dependency_overrides.pop(get_estimate_rate_limiter, None)


def test_rate_limiter_prunes_old_users():
    now = datetime(2026, 12, 14, 12, 0, tzinfo=timezone.utc)
    limiter = EstimateRateLimiter(per_minute=6, daily_cap=30, clock=lambda: now)
    for i in range(5):
        limiter.check_and_reserve(f"user-{i}", "UTC")
    assert limiter.tracked_user_count == 5

    now = datetime(2026, 12, 18, 12, 0, tzinfo=timezone.utc)
    limiter.check_and_reserve("fresh-user", "UTC")
    assert limiter.tracked_user_count == 1


# --- Logging privacy ---

@pytest.mark.asyncio
async def test_estimate_logs_never_leak_text_image_key_or_answer(
    client, estimate_overrides, ai_stub, caplog
):
    secret_text = "SUPER_SECRET_USER_TEXT_987"
    secret_dish = "SECRET_MODEL_DISH_654"
    ai_stub.response = {
        "dishes": [
            {"name": secret_dish, "calories": 300, "protein_g": 20, "carbs_g": 30, "fat_g": 10}
        ],
        "confidence": "high",
    }

    with caplog.at_level(logging.DEBUG):
        res = await client.post("/api/meals/estimate", json={"text": secret_text})
    assert res.status_code == 200
    assert secret_text not in caplog.text
    assert secret_dish not in caplog.text


# --- GeminiProvider with httpx.MockTransport ---

@pytest.mark.asyncio
async def test_gemini_provider_request_contract_and_response_parsing(caplog):
    captured: list[httpx.Request] = []

    def handler(request: httpx.Request) -> httpx.Response:
        captured.append(request)
        return httpx.Response(
            200,
            json={
                "status": "completed",
                "steps": [
                    {"type": "thought", "content": [{"type": "text", "text": "thinking..."}]},
                    {
                        "type": "model_output",
                        "content": [
                            {
                                "type": "text",
                                "text": json.dumps(
                                    {
                                        "dishes": [
                                            {
                                                "name": "Oatmeal",
                                                "calories": 300,
                                                "protein_g": 10.0,
                                                "carbs_g": 50.0,
                                                "fat_g": 6.0,
                                            }
                                        ],
                                        "confidence": "high",
                                    }
                                ),
                            }
                        ],
                    },
                ],
            },
        )

    provider = GeminiProvider(
        api_key="SECRET_GEMINI_KEY_XYZ",
        model="gemini-3.5-flash-lite",
        transport=httpx.MockTransport(handler),
    )
    img_bytes = b"\xff\xd8\xff\xe0test"
    result = await provider.generate_json(
        instructions="Estimate food only.",
        text="Bowl of oats",
        image=ImageInput(data=img_bytes, mime_type="image/jpeg"),
        schema={"type": "object"},
    )

    assert len(captured) == 1
    req = captured[0]
    assert str(req.url) == GEMINI_INTERACTIONS_URL
    assert "SECRET_GEMINI_KEY_XYZ" not in str(req.url)
    assert req.headers.get("x-goog-api-key") == "SECRET_GEMINI_KEY_XYZ"
    assert "api-revision" not in {k.lower() for k in req.headers.keys()}

    sent_body = json.loads(req.content.decode())
    assert sent_body["model"] == "gemini-3.5-flash-lite"
    assert sent_body["store"] is False
    assert sent_body["system_instruction"] == "Estimate food only."
    assert sent_body["input"] == [
        {
            "type": "image",
            "mime_type": "image/jpeg",
            "data": base64.b64encode(img_bytes).decode(),
        },
        {"type": "text", "text": "Bowl of oats"},
    ]
    assert sent_body["response_format"] == {
        "type": "text",
        "mime_type": "application/json",
        "schema": {"type": "object"},
    }
    assert sent_body["generation_config"] == {
        "thinking_level": "low",
        "max_output_tokens": 4096,
    }
    assert "temperature" not in sent_body

    assert result["confidence"] == "high"
    assert result["dishes"][0]["name"] == "Oatmeal"


@pytest.mark.asyncio
@pytest.mark.parametrize(
    "status_code,payload",
    [
        (401, {"error": {"code": 401, "message": "API_KEY_INVALID_SECRET_BODY"}}),
        (403, {"error": {"code": 403, "message": "PERMISSION_DENIED_SECRET_BODY"}}),
        (429, {"error": {"code": 429, "message": "QUOTA_EXCEEDED_SECRET_BODY"}}),
        (500, {"error": {"code": 500, "message": "INTERNAL_SECRET_BODY"}}),
        (200, {"status": "incomplete", "steps": []}),
        (200, {"status": "failed", "steps": []}),
        (200, {"status": "completed", "output_text": "{\"dishes\": []}"}),
        (200, {"status": "completed", "steps": [{"type": "model_output", "content": [{"type": "text", "text": "not-json"}]}]}),
    ],
)
async def test_gemini_provider_failures_raise_ai_unavailable_without_leaking(
    status_code, payload, caplog
):
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(status_code, json=payload)

    provider = GeminiProvider(
        api_key="SECRET_KEY_123",
        model="gemini-3.5-flash-lite",
        transport=httpx.MockTransport(handler),
    )

    with caplog.at_level(logging.DEBUG):
        with pytest.raises(AIUnavailable):
            await provider.generate_json(
                instructions="inst",
                text="SECRET_USER_TEXT_ABC",
                image=None,
                schema={"type": "object"},
            )

    assert "SECRET_KEY_123" not in caplog.text
    assert "SECRET_USER_TEXT_ABC" not in caplog.text
    assert "SECRET_BODY" not in caplog.text


@pytest.mark.asyncio
async def test_gemini_provider_timeout_raises_ai_unavailable():
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ReadTimeout("timed out", request=request)

    provider = GeminiProvider(
        api_key="SECRET_KEY_123",
        model="gemini-3.5-flash-lite",
        transport=httpx.MockTransport(handler),
    )
    assert provider.timeout_seconds == 15.0

    with pytest.raises(AIUnavailable):
        await provider.generate_json(
            instructions="inst",
            text="oats",
            image=None,
            schema={"type": "object"},
        )


# --- Request body size cap & non-blocking decode/strip ---

@pytest.mark.asyncio
async def test_estimate_rejects_oversized_content_length_413_without_reading_or_charging_quota(
    client, clock_state, ai_stub
):
    limiter = EstimateRateLimiter(
        per_minute=1,
        daily_cap=1,
        clock=lambda: clock_state["now"],
    )
    app.dependency_overrides[get_ai_provider] = lambda: ai_stub
    app.dependency_overrides[get_estimate_rate_limiter] = lambda: limiter
    read_chunks: list[bytes] = []

    async def body_stream():
        read_chunks.append(b"should_not_be_read")
        yield b'{"text": "chicken"}'

    try:
        res = await client.post(
            "/api/meals/estimate",
            content=body_stream(),
            headers={
                "content-type": "application/json",
                "content-length": str(2_100_001),
            },
        )
        assert res.status_code == 413
        assert res.json()["detail"] == "That photo is too large. Try another one."
        assert read_chunks == []
        assert len(ai_stub.calls) == 0

        # Quota was not consumed by the 413 rejection
        ok = await client.post("/api/meals/estimate", json={"text": "chicken"})
        assert ok.status_code == 200
    finally:
        app.dependency_overrides.pop(get_ai_provider, None)
        app.dependency_overrides.pop(get_estimate_rate_limiter, None)


@pytest.mark.asyncio
async def test_estimate_rejects_oversized_streamed_body_without_content_length_413(
    client, clock_state, ai_stub
):
    limiter = EstimateRateLimiter(
        per_minute=1,
        daily_cap=1,
        clock=lambda: clock_state["now"],
    )
    app.dependency_overrides[get_ai_provider] = lambda: ai_stub
    app.dependency_overrides[get_estimate_rate_limiter] = lambda: limiter

    async def oversized_stream():
        yield b'{"text": "'
        # 5 chunks of 500,000 bytes = 2,500,000 > 2,100,000, no Content-Length header
        for _ in range(5):
            yield b"a" * 500_000
        yield b'"}'

    try:
        res = await client.post(
            "/api/meals/estimate",
            content=oversized_stream(),
            headers={"content-type": "application/json"},
        )
        assert res.status_code == 413
        assert res.json()["detail"] == "That photo is too large. Try another one."
        assert len(ai_stub.calls) == 0

        # Quota was not consumed by the 413 rejection
        ok = await client.post("/api/meals/estimate", json={"text": "chicken"})
        assert ok.status_code == 200
    finally:
        app.dependency_overrides.pop(get_ai_provider, None)
        app.dependency_overrides.pop(get_estimate_rate_limiter, None)


def test_strip_jpeg_handles_large_scan_stuffed_bytes_and_rst_markers():
    gps = b"GPS_SECRET"
    scan_payload = (
        (b"\x11\x22\x33\x44" * 50_000)
        + b"\xff\x00"  # byte-stuffed 0xFF
        + b"\xff\xd0"  # RST0 marker
        + b"\xff\xff"  # fill byte before EOI
    )
    jpeg = (
        b"\xff\xd8"
        + b"\xff\xe1"
        + struct.pack(">H", len(gps) + 2)
        + gps
        + b"\xff\xda\x00\x04\x01\x00"
        + scan_payload
        + b"\xd9"
    )
    cleaned = strip_image_metadata(jpeg, "image/jpeg")
    assert gps not in cleaned
    assert b"\xff\x00" in cleaned
    assert b"\xff\xd0" in cleaned
    assert cleaned.endswith(b"\xff\xd9")


@pytest.mark.asyncio
async def test_endpoint_runs_decode_and_strip_off_event_loop_thread(
    client, estimate_overrides, ai_stub, monkeypatch
):
    import backend.routers.meals as meals_router

    event_loop_thread = threading.get_ident()
    observed_threads: list[int] = []
    real_validate = meals_router.validate_estimate_request

    def spy_validate(body):
        observed_threads.append(threading.get_ident())
        return real_validate(body)

    monkeypatch.setattr(meals_router, "validate_estimate_request", spy_validate)
    jpeg = _make_jpeg((0xE0, b"JFIF\x00"))
    res = await client.post(
        "/api/meals/estimate",
        json={"image_base64": base64.b64encode(jpeg).decode(), "mime_type": "image/jpeg"},
    )
    assert res.status_code == 200
    assert len(observed_threads) == 1
    assert observed_threads[0] != event_loop_thread
