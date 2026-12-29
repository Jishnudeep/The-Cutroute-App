import logging
from pathlib import Path
from urllib.parse import urlparse

from pydantic import Field, ValidationError, ValidationInfo, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

logger = logging.getLogger("cutroute.config")

# Resolved from this file so it works from any working directory.
ENV_FILE = Path(__file__).resolve().parent / ".env"

VERIFIER_MISSING_MESSAGE = (
    "Missing token verifier setting: set SUPABASE_JWT_SECRET or SUPABASE_JWKS_URL "
    "in backend/.env or the environment."
)


class ConfigurationError(RuntimeError):
    """Raised when required application configuration is missing or invalid."""


class _RawVerifierSettings(BaseSettings):
    SUPABASE_JWT_SECRET: str | None = None
    SUPABASE_JWKS_URL: str | None = None

    model_config = SettingsConfigDict(env_file=ENV_FILE, extra="ignore")


class Settings(BaseSettings):
    SUPABASE_URL: str
    SUPABASE_KEY: str
    SUPABASE_JWT_SECRET: str | None = None
    SUPABASE_JWKS_URL: str | None = None
    GEMINI_API_KEY: str | None = None
    GEMINI_MODEL: str = "gemini-3.5-flash-lite"
    GEMINI_COMPLEX_MODEL: str = "gemini-helium"
    GEMINI_ROUTER_MODEL: str = "gemini-decision-2"
    GEMINI_SEARCH_MODEL: str = "gemini-2.5-flash-lite"
    GEMINI_SEARCH_BACKUP_MODEL: str = "gemma-4-26b-a4b-it"
    GEMINI_FREE_TIER: bool = True
    ESTIMATE_DAILY_CAP: int = Field(default=30, ge=1)
    ESTIMATE_PER_MINUTE: int = Field(default=6, ge=1)
    REVIEW_DAILY_CAP: int = Field(default=10, ge=1)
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

    @field_validator("SUPABASE_JWT_SECRET", mode="before")
    @classmethod
    def _normalize_jwt_secret(cls, value: str | None) -> str | None:
        if value is None:
            return None
        if not isinstance(value, str):
            raise ValueError("SUPABASE_JWT_SECRET must be a string")
        stripped = value.strip()
        return stripped or None

    @field_validator("SUPABASE_JWKS_URL", mode="before")
    @classmethod
    def _validate_supabase_jwks_url(cls, value: str | None) -> str | None:
        if value is None:
            return None
        if not isinstance(value, str):
            raise ValueError("SUPABASE_JWKS_URL must be a valid https URL")
        stripped = value.strip()
        if not stripped:
            return None
        parsed = urlparse(stripped)
        if parsed.scheme != "https" or not parsed.netloc:
            raise ValueError("SUPABASE_JWKS_URL must be a valid https URL")
        return stripped

    @field_validator("GEMINI_API_KEY", mode="before")
    @classmethod
    def _normalize_gemini_api_key(cls, value: str | None) -> str | None:
        if value is None:
            return None
        if not isinstance(value, str):
            raise ValueError("GEMINI_API_KEY must be a string")
        stripped = value.strip()
        return stripped or None

    @field_validator(
        "GEMINI_MODEL",
        "GEMINI_COMPLEX_MODEL",
        "GEMINI_ROUTER_MODEL",
        "GEMINI_SEARCH_MODEL",
        "GEMINI_SEARCH_BACKUP_MODEL",
        mode="before",
    )
    @classmethod
    def _normalize_gemini_model(cls, value: str | None, info: ValidationInfo) -> str:
        field_name = info.field_name or "GEMINI_MODEL"
        default = str(cls.model_fields[field_name].default)
        if value is None:
            return default
        if not isinstance(value, str):
            raise ValueError(f"{field_name} must be a string")
        stripped = value.strip()
        return stripped or default

    @model_validator(mode="after")
    def _require_token_verifier(self) -> "Settings":
        if not self.SUPABASE_JWT_SECRET and not self.SUPABASE_JWKS_URL:
            raise ValueError(VERIFIER_MISSING_MESSAGE)
        return self


def _has_any_verifier(env_file: Path | None) -> bool:
    raw = _RawVerifierSettings(_env_file=env_file)
    has_secret = bool(raw.SUPABASE_JWT_SECRET and raw.SUPABASE_JWT_SECRET.strip())
    has_jwks = bool(raw.SUPABASE_JWKS_URL and raw.SUPABASE_JWKS_URL.strip())
    return has_secret or has_jwks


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
        verifier_missing = not _has_any_verifier(env_file)

        parts: list[str] = []
        if fields:
            names = ", ".join(fields)
            parts.append(
                f"Missing or invalid required setting(s): {names}. "
                "Set them in backend/.env or the environment."
            )
            logger.error("Missing or invalid required setting(s): %s", names)
        if verifier_missing:
            parts.append(VERIFIER_MISSING_MESSAGE)
            logger.error(VERIFIER_MISSING_MESSAGE)
        if not parts:
            parts.append(
                "Missing or invalid required setting(s): unknown. "
                "Set them in backend/.env or the environment."
            )
            logger.error("Missing or invalid required setting(s): unknown")

        raise ConfigurationError(" ".join(parts)) from None


settings: Settings = get_settings()
