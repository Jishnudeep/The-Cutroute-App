import logging
from pathlib import Path
from urllib.parse import urlparse

from pydantic import ValidationError, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

logger = logging.getLogger("cutroute.config")

# Resolved from this file so it works from any working directory.
ENV_FILE = Path(__file__).resolve().parent / ".env"


class ConfigurationError(RuntimeError):
    """Raised when required application configuration is missing or invalid."""


class Settings(BaseSettings):
    SUPABASE_URL: str
    SUPABASE_KEY: str
    SUPABASE_JWT_SECRET: str | None = None
    SUPABASE_JWKS_URL: str | None = None
    GEMINI_API_KEY: str | None = None
    CORS_ALLOW_ORIGINS: str | None = None

    model_config = SettingsConfigDict(env_file=ENV_FILE, extra="ignore")

    @field_validator("SUPABASE_URL")
    @classmethod
    def _validate_supabase_url(cls, value: str) -> str:
        stripped = value.strip()
        parsed = urlparse(stripped)
        if not stripped or parsed.scheme not in ("http", "https") or not parsed.netloc:
            raise ValueError("SUPABASE_URL must be a valid http or https URL")
        return stripped

    @field_validator("SUPABASE_KEY")
    @classmethod
    def _validate_supabase_key(cls, value: str) -> str:
        stripped = value.strip()
        if not stripped:
            raise ValueError("SUPABASE_KEY must not be blank")
        return stripped


def get_settings(env_file: Path | None = ENV_FILE) -> Settings:
    """Load and validate application settings without exposing any values."""
    try:
        return Settings(_env_file=env_file)
    except ValidationError as exc:
        fields = list(
            dict.fromkeys(
                str(err["loc"][0])
                for err in exc.errors(include_url=False, include_input=False)
                if err.get("loc")
            )
        )
        names = ", ".join(fields) if fields else "unknown"
        message = (
            f"Missing or invalid required setting(s): {names}. "
            "Set them in backend/.env or the environment."
        )
        logger.error("Missing or invalid required setting(s): %s", names)
        raise ConfigurationError(message) from None


settings: Settings = get_settings()
