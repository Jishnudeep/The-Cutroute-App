from datetime import datetime, timedelta, timezone

import httpx
import pytest

from backend.services.ai.gemini import GeminiProvider
from backend.services.ai.model_limits import ModelLimits, ModelRateLimiter
from backend.services.ai.provider import AIUnavailable

MODEL = "gemini-helium"
# 10:00 in Los Angeles (UTC-8), so the daily reset is 14 hours away.
START = datetime(2026, 12, 14, 18, 0, tzinfo=timezone.utc)


class Clock:
    def __init__(self) -> None:
        self.now = START

    def __call__(self) -> datetime:
        return self.now

    def advance(self, seconds: float) -> None:
        self.now += timedelta(seconds=seconds)


def _limiter(clock: Clock, *, per_minute: int = 2, per_day: int = 3) -> ModelRateLimiter:
    return ModelRateLimiter({MODEL: ModelLimits(per_minute, per_day)}, clock=clock)


def _quota_body(*, quota_id: str, retry: str | None = None) -> dict:
    details: list[dict] = [{"violations": [{"quotaId": quota_id}]}]
    if retry is not None:
        details.append({"retryDelay": retry})
    return {"error": {"code": 429, "details": details}}


def test_minute_limit_frees_up_after_sixty_seconds():
    clock = Clock()
    limiter = _limiter(clock)
    assert limiter.try_acquire(MODEL)
    clock.advance(30)
    assert limiter.try_acquire(MODEL)
    assert not limiter.try_acquire(MODEL)
    clock.advance(29.9)
    assert not limiter.try_acquire(MODEL)
    clock.advance(0.1)
    assert limiter.try_acquire(MODEL)


def test_daily_limit_resets_at_midnight_pacific_not_utc():
    clock = Clock()
    limiter = _limiter(clock, per_minute=10, per_day=1)
    assert limiter.try_acquire(MODEL)
    clock.now = datetime(2026, 12, 15, 7, 59, tzinfo=timezone.utc)
    assert not limiter.try_acquire(MODEL)
    clock.now = datetime(2026, 12, 15, 8, 0, tzinfo=timezone.utc)
    assert limiter.try_acquire(MODEL)


def test_has_room_checks_several_requests_without_reserving():
    limiter = _limiter(Clock())
    assert limiter.has_room(MODEL, 2)
    assert limiter.has_room(MODEL, 2)
    assert not limiter.has_room(MODEL, 3)
    limiter.record(MODEL)
    assert not limiter.has_room(MODEL, 2)


def test_models_are_counted_separately_and_unknown_ones_are_not_limited():
    limiter = _limiter(Clock(), per_minute=1)
    assert limiter.try_acquire(MODEL)
    assert not limiter.try_acquire(MODEL)
    assert all(limiter.try_acquire("other") for _ in range(50))


@pytest.mark.parametrize(
    ("body", "blocked_seconds"),
    [
        (_quota_body(quota_id="GenerateRequestsPerMinutePerProjectPerModel", retry="12.3s"), 14),
        (_quota_body(quota_id="GenerateRequestsPerMinutePerProjectPerModel"), 60),
        (_quota_body(quota_id="GenerateRequestsPerDayPerProjectPerModel-FreeTier", retry="5s"), 14 * 3600),
        (None, 60),
        ({"error": {"details": "bad"}}, 60),
        ({"error": {"details": [None, {"violations": 3, "retryDelay": 7}]}}, 60),
    ],
)
def test_quota_error_blocks_until_google_resets(body, blocked_seconds):
    clock = Clock()
    limiter = ModelRateLimiter(clock=clock)
    limiter.note_quota_error(MODEL, body)
    clock.advance(blocked_seconds - 1)
    assert not limiter.has_room(MODEL)
    clock.advance(1)
    assert limiter.has_room(MODEL)


def test_shorter_block_never_replaces_a_longer_one():
    clock = Clock()
    limiter = ModelRateLimiter(clock=clock)
    limiter.note_quota_error(MODEL, _quota_body(quota_id="PerDay"))
    limiter.note_quota_error(MODEL, _quota_body(quota_id="PerMinute", retry="1s"))
    clock.advance(3600)
    assert not limiter.has_room(MODEL)


@pytest.mark.asyncio
async def test_direct_provider_counts_requests_and_notes_quota_errors():
    limiter = _limiter(Clock(), per_minute=1)
    calls = 0

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal calls
        calls += 1
        return httpx.Response(429, json=_quota_body(quota_id="PerDay"))

    provider = GeminiProvider(
        api_key="k", model=MODEL, limiter=limiter, transport=httpx.MockTransport(handler)
    )
    for _ in range(2):
        with pytest.raises(AIUnavailable):
            await provider.generate_json(instructions="i", text="t", image=None, schema={})
    # The last resort still asks Google even when the local count says the model is full.
    assert calls == 2
    assert not limiter.has_room(MODEL)
