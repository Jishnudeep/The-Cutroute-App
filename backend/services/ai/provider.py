from dataclasses import dataclass
from typing import Protocol


@dataclass(frozen=True)
class ImageInput:
    """Validated, metadata-stripped image bytes ready for an AI provider."""

    data: bytes
    mime_type: str


class AIUnavailable(Exception):
    """Raised when the AI provider cannot produce a valid estimate."""


class AIProvider(Protocol):
    @property
    def is_configured(self) -> bool: ...

    async def generate_json(
        self,
        *,
        instructions: str,
        text: str | None,
        image: ImageInput | None,
        schema: dict,
    ) -> dict: ...
