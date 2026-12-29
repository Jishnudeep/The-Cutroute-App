"""Keeps Gemini calls inside each model's own request limits.

Google counts requests per project and per model, not per app user, so this is separate from
EstimateRateLimiter. Counts live in process memory: another server instance has its own, which
is why a 429 from Google also blocks the model here until Google's limit is due to reset.
"""

from collections import deque
from collections.abc import Callable, Mapping
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
import math
import re

from backend.services.dates import local_date, local_day_end_utc, utc_now

# Google resets daily request limits at midnight Pacific time.
_QUOTA_TIMEZONE = "America/Los_Angeles"
_WINDOW = timedelta(seconds=60)
_DEFAULT_BLOCK_SECONDS = 60.0
_MAX_RETRY_DELAY_SECONDS = 3600.0
_RETRY_DELAY = re.compile(r"^(\d+(?:\.\d+)?)s$")


@dataclass(frozen=True)
class ModelLimits:
    per_minute: int
    per_day: int


# From the project's AI Studio rate limit page, free tier, 29 December 2026.
FREE_TIER_LIMITS: Mapping[str, ModelLimits] = {
    "gemini-helium": ModelLimits(per_minute=5, per_day=20),
    "gemini-3.5-flash-lite": ModelLimits(per_minute=15, per_day=500),
    "gemini-2.5-flash-lite": ModelLimits(per_minute=10, per_day=20),
    "gemma-4-26b-a4b-it": ModelLimits(per_minute=30, per_day=14_400),
    "gemini-decision-2": ModelLimits(per_minute=200, per_day=10_000),
}


@dataclass
class _ModelUsage:
    recent: deque[datetime] = field(default_factory=deque)
    day: date | None = None
    day_count: int = 0
    blocked_until: datetime | None = None


class ModelRateLimiter:
    """Counts requests per model and remembers when Google has refused one for quota."""

    def __init__(
        self,
        limits: Mapping[str, ModelLimits] | None = None,
        *,
        clock: Callable[[], datetime] = utc_now,
    ) -> None:
        self._limits = dict(limits or {})
        self._clock = clock
        self._usage: dict[str, _ModelUsage] = {}

    def _current(self, model: str) -> tuple[_ModelUsage, datetime]:
        now = self._clock()
        usage = self._usage.setdefault(model, _ModelUsage())
        while usage.recent and now - usage.recent[0] >= _WINDOW:
            usage.recent.popleft()
        today = local_date(now, _QUOTA_TIMEZONE)
        if usage.day != today:
            usage.day = today
            usage.day_count = 0
        if usage.blocked_until is not None and now >= usage.blocked_until:
            usage.blocked_until = None
        return usage, now

    def has_room(self, model: str, requests: int = 1) -> bool:
        """Whether this many more requests fit now. Reserves nothing."""
        usage, _ = self._current(model)
        if usage.blocked_until is not None:
            return False
        limits = self._limits.get(model)
        if limits is None:
            return True
        return (
            len(usage.recent) + requests <= limits.per_minute
            and usage.day_count + requests <= limits.per_day
        )

    def record(self, model: str) -> None:
        """Count a request that is about to be sent."""
        usage, now = self._current(model)
        usage.recent.append(now)
        usage.day_count += 1

    def try_acquire(self, model: str) -> bool:
        """Count one request if it fits, otherwise return False."""
        if not self.has_room(model):
            return False
        self.record(model)
        return True

    def note_quota_error(self, model: str, body: object = None) -> None:
        """Block a model after a 429, for as long as Google's error body says to."""
        usage, now = self._current(model)
        is_daily, retry_seconds = _read_quota_error(body)
        if is_daily:
            until = local_day_end_utc(local_date(now, _QUOTA_TIMEZONE), _QUOTA_TIMEZONE)
        else:
            until = now + timedelta(seconds=retry_seconds or _DEFAULT_BLOCK_SECONDS)
        if usage.blocked_until is None or until > usage.blocked_until:
            usage.blocked_until = until


def _read_quota_error(body: object) -> tuple[bool, float | None]:
    """Return (daily limit reached, retry delay in seconds) from a Google error body."""
    error = body.get("error") if isinstance(body, dict) else None
    details = error.get("details") if isinstance(error, dict) else None
    is_daily = False
    retry_seconds: float | None = None
    for detail in details if isinstance(details, list) else []:
        if not isinstance(detail, dict):
            continue
        violations = detail.get("violations")
        for violation in violations if isinstance(violations, list) else []:
            if isinstance(violation, dict) and "PerDay" in str(violation.get("quotaId", "")):
                is_daily = True
        match = _RETRY_DELAY.match(str(detail.get("retryDelay", "")))
        if match:
            # Round up so the retry never lands just before the limit resets.
            retry_seconds = min(math.ceil(float(match.group(1))) + 1, _MAX_RETRY_DELAY_SECONDS)
    return is_daily, retry_seconds
