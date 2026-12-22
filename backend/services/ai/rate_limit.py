from collections import deque
from collections.abc import Callable
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta

from backend.services.dates import local_date, utc_now


class RateLimitExceeded(Exception):
    """Raised when a user exceeds the per-minute or daily cap."""

    def __init__(self, detail: str) -> None:
        super().__init__(detail)
        self.detail = detail


@dataclass
class _UserUsage:
    minute_hits: deque[datetime] = field(default_factory=deque)
    day: date | None = None
    day_count: int = 0


class EstimateRateLimiter:
    """In-memory per-user rate limiter with daily cap and optional per-minute cap.

    Counts are kept in process memory (no database table exists for them), so
    counts restart with the server and apply per worker process.
    """

    def __init__(
        self,
        *,
        daily_cap: int,
        per_minute: int | None = None,
        daily_message: str = "You've used today's {daily_cap} estimates. You can still type the numbers in.",
        minute_message: str = "That's a lot of estimates at once. Wait a minute and try again.",
        clock: Callable[[], datetime] = utc_now,
    ) -> None:
        self.per_minute = per_minute
        self.daily_cap = daily_cap
        self._daily_message = daily_message
        self._minute_message = minute_message
        self._clock = clock
        self._users: dict[str, _UserUsage] = {}

    @property
    def tracked_user_count(self) -> int:
        return len(self._users)

    def _prune_minute_window(self, usage: _UserUsage, now: datetime) -> None:
        while usage.minute_hits and (now - usage.minute_hits[0]).total_seconds() >= 60.0:
            usage.minute_hits.popleft()

    def _prune_stale_users(self, now: datetime) -> None:
        # 2 days comfortably covers every IANA timezone offset (+/- 14h).
        stale_cutoff = now.date() - timedelta(days=2)
        to_delete: list[str] = []
        for uid, usage in self._users.items():
            self._prune_minute_window(usage, now)
            if not usage.minute_hits and (usage.day is None or usage.day < stale_cutoff):
                to_delete.append(uid)
        for uid in to_delete:
            del self._users[uid]

    def check_and_reserve(self, user_id: str, tz_name: str) -> None:
        now = self._clock()
        self._prune_stale_users(now)

        usage = self._users.get(user_id)
        if usage is None:
            usage = _UserUsage()
            self._users[user_id] = usage

        if self.per_minute is not None:
            self._prune_minute_window(usage, now)
        today = local_date(now, tz_name)
        if usage.day != today:
            usage.day = today
            usage.day_count = 0

        if usage.day_count >= self.daily_cap:
            raise RateLimitExceeded(self._daily_message.format(daily_cap=self.daily_cap))
        if self.per_minute is not None and len(usage.minute_hits) >= self.per_minute:
            raise RateLimitExceeded(self._minute_message)

        if self.per_minute is not None:
            usage.minute_hits.append(now)
        usage.day_count += 1

    def remaining(self, user_id: str, tz_name: str) -> int:
        """Return remaining daily quota for user_id without consuming a slot."""
        now = self._clock()
        today = local_date(now, tz_name)
        usage = self._users.get(user_id)
        if usage is None or usage.day != today:
            return self.daily_cap
        return max(0, self.daily_cap - usage.day_count)
