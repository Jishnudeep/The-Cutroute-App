from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

# Resolved from this file so it works from any working directory.
ENV_FILE = Path(__file__).resolve().parent / ".env"


class Settings(BaseSettings):
    SUPABASE_URL: str
    SUPABASE_KEY: str
    SUPABASE_JWT_SECRET: str | None = None
    SUPABASE_JWKS_URL: str | None = None
    GEMINI_API_KEY: str | None = None
    CORS_ALLOW_ORIGINS: str | None = None

    model_config = SettingsConfigDict(env_file=ENV_FILE, extra="ignore")


def get_settings() -> Settings:
    return Settings()


try:
    settings = Settings()
except Exception:
    settings = None  # type: ignore
