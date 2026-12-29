import logging
import os
import subprocess
import sys
import traceback
from pathlib import Path

import pytest

from backend import config


def test_env_file_is_backend_dot_env_regardless_of_cwd(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)

    env_file = Path(config.Settings.model_config["env_file"])

    assert env_file.is_absolute()
    assert env_file.name == ".env"
    assert env_file.parent.name == "backend"


def test_missing_required_settings_raises_exact_message(tmp_path, monkeypatch):
    monkeypatch.delenv("SUPABASE_URL", raising=False)
    monkeypatch.delenv("SUPABASE_KEY", raising=False)

    with pytest.raises(RuntimeError) as exc_info:
        config.get_settings(env_file=tmp_path / "missing.env")

    assert (
        str(exc_info.value)
        == "Missing or invalid required setting(s): SUPABASE_URL, SUPABASE_KEY. "
        "Set them in backend/.env or the environment."
    )


def test_single_missing_required_setting_names_only_missing_key(tmp_path, monkeypatch):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.delenv("SUPABASE_KEY", raising=False)

    with pytest.raises(RuntimeError) as exc_info:
        config.get_settings(env_file=tmp_path / "missing.env")

    assert (
        str(exc_info.value)
        == "Missing or invalid required setting(s): SUPABASE_KEY. "
        "Set them in backend/.env or the environment."
    )


def test_invalid_setting_value_is_never_leaked_in_error_traceback_or_logs(
    tmp_path, monkeypatch, caplog
):
    fake_secret = "FAKE_SECRET_TOKEN_DO_NOT_LEAK_42"
    monkeypatch.setenv("SUPABASE_URL", fake_secret)
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")

    with caplog.at_level(logging.DEBUG):
        with pytest.raises(RuntimeError) as exc_info:
            config.get_settings(env_file=tmp_path / "missing.env")
        formatted_tb = "".join(
            traceback.format_exception(
                type(exc_info.value), exc_info.value, exc_info.value.__traceback__
            )
        )

    msg = str(exc_info.value)
    assert "SUPABASE_URL" in msg
    for fragment in (fake_secret, "FAKE_SECRET", "DO_NOT_LEAK", "42"):
        assert fragment not in msg
        assert fragment not in formatted_tb
        assert fragment not in caplog.text


def test_startup_import_fails_loudly_without_leaking_values():
    fake_secret = "STARTUP_SECRET_XYZ_999"
    env = os.environ.copy()
    env["SUPABASE_URL"] = fake_secret
    env["SUPABASE_KEY"] = "   "

    repo_root = str(Path(__file__).resolve().parents[2])
    proc = subprocess.run(
        [sys.executable, "-c", "import backend.config"],
        cwd=repo_root,
        env=env,
        capture_output=True,
        text=True,
    )

    assert proc.returncode != 0
    combined_output = proc.stdout + proc.stderr
    assert (
        "Missing or invalid required setting(s): SUPABASE_URL, SUPABASE_KEY. "
        "Set them in backend/.env or the environment."
    ) in combined_output
    assert fake_secret not in combined_output
    for fragment in ("STARTUP_SECRET", "XYZ", "999"):
        assert fragment not in combined_output


def test_missing_both_token_verifiers_raises_exact_message(tmp_path, monkeypatch):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")
    monkeypatch.delenv("SUPABASE_JWT_SECRET", raising=False)
    monkeypatch.delenv("SUPABASE_JWKS_URL", raising=False)

    with pytest.raises(config.ConfigurationError) as exc_info:
        config.get_settings(env_file=tmp_path / "missing.env")

    assert (
        str(exc_info.value)
        == "Missing token verifier setting: set SUPABASE_JWT_SECRET or SUPABASE_JWKS_URL "
        "in backend/.env or the environment."
    )


def test_blank_token_verifiers_raises_exact_message(tmp_path, monkeypatch):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")
    monkeypatch.setenv("SUPABASE_JWT_SECRET", "   ")
    monkeypatch.setenv("SUPABASE_JWKS_URL", "\t ")

    with pytest.raises(config.ConfigurationError) as exc_info:
        config.get_settings(env_file=tmp_path / "missing.env")

    assert (
        str(exc_info.value)
        == "Missing token verifier setting: set SUPABASE_JWT_SECRET or SUPABASE_JWKS_URL "
        "in backend/.env or the environment."
    )


def test_only_jwt_secret_loads_and_normalizes_blank_jwks_to_none(tmp_path, monkeypatch):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")
    monkeypatch.setenv("SUPABASE_JWT_SECRET", "test-secret-only")
    monkeypatch.setenv("SUPABASE_JWKS_URL", "   ")

    loaded = config.get_settings(env_file=tmp_path / "missing.env")

    assert loaded.SUPABASE_JWT_SECRET == "test-secret-only"
    assert loaded.SUPABASE_JWKS_URL is None


def test_only_jwks_url_loads_and_normalizes_blank_secret_to_none(tmp_path, monkeypatch):
    jwks = "https://example.supabase.co/auth/v1/.well-known/jwks.json"
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")
    monkeypatch.setenv("SUPABASE_JWT_SECRET", "   ")
    monkeypatch.setenv("SUPABASE_JWKS_URL", jwks)

    loaded = config.get_settings(env_file=tmp_path / "missing.env")

    assert loaded.SUPABASE_JWT_SECRET is None
    assert loaded.SUPABASE_JWKS_URL == jwks


@pytest.mark.parametrize(
    "bad_jwks",
    [
        "http://FAKE_JWKS_HTTP_SECRET_123.example.com/jwks.json",
        "FAKE_JWKS_NOT_A_URL_SECRET_456",
        "https:///no-host-FAKE_JWKS_SECRET_789",
    ],
)
def test_invalid_jwks_url_names_field_and_never_leaks_value(
    tmp_path, monkeypatch, caplog, bad_jwks
):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")
    monkeypatch.delenv("SUPABASE_JWT_SECRET", raising=False)
    monkeypatch.setenv("SUPABASE_JWKS_URL", bad_jwks)

    with caplog.at_level(logging.DEBUG):
        with pytest.raises(config.ConfigurationError) as exc_info:
            config.get_settings(env_file=tmp_path / "missing.env")
        formatted_tb = "".join(
            traceback.format_exception(
                type(exc_info.value), exc_info.value, exc_info.value.__traceback__
            )
        )

    msg = str(exc_info.value)
    assert (
        msg
        == "Missing or invalid required setting(s): SUPABASE_JWKS_URL. "
        "Set them in backend/.env or the environment."
    )
    for fragment in (bad_jwks, "FAKE_JWKS", "123", "456", "789"):
        assert fragment not in msg
        assert fragment not in formatted_tb
        assert fragment not in caplog.text


def test_missing_url_key_and_verifier_reports_combined_message(tmp_path, monkeypatch):
    monkeypatch.delenv("SUPABASE_URL", raising=False)
    monkeypatch.delenv("SUPABASE_KEY", raising=False)
    monkeypatch.delenv("SUPABASE_JWT_SECRET", raising=False)
    monkeypatch.delenv("SUPABASE_JWKS_URL", raising=False)

    with pytest.raises(config.ConfigurationError) as exc_info:
        config.get_settings(env_file=tmp_path / "missing.env")

    assert (
        str(exc_info.value)
        == "Missing or invalid required setting(s): SUPABASE_URL, SUPABASE_KEY. "
        "Set them in backend/.env or the environment. "
        "Missing token verifier setting: set SUPABASE_JWT_SECRET or SUPABASE_JWKS_URL "
        "in backend/.env or the environment."
    )


def test_ai_estimate_settings_defaults_and_blank_key(tmp_path, monkeypatch):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")
    monkeypatch.setenv("SUPABASE_JWT_SECRET", "test-secret-only")
    monkeypatch.setenv("GEMINI_API_KEY", "   ")
    monkeypatch.delenv("GEMINI_MODEL", raising=False)
    monkeypatch.delenv("GEMINI_SEARCH_MODEL", raising=False)
    monkeypatch.delenv("ESTIMATE_DAILY_CAP", raising=False)
    monkeypatch.delenv("ESTIMATE_PER_MINUTE", raising=False)

    loaded = config.get_settings(env_file=tmp_path / "missing.env")

    assert loaded.GEMINI_API_KEY is None
    assert loaded.GEMINI_MODEL == "gemini-3.5-flash-lite"
    assert loaded.GEMINI_SEARCH_MODEL == "gemini-2.5-flash-lite"
    assert loaded.ESTIMATE_DAILY_CAP == 30
    assert loaded.ESTIMATE_PER_MINUTE == 6
    assert loaded.REVIEW_DAILY_CAP == 10


def test_gemini_model_and_search_model_blank_fall_back_to_defaults(tmp_path, monkeypatch):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")
    monkeypatch.setenv("SUPABASE_JWT_SECRET", "test-secret-only")
    monkeypatch.setenv("GEMINI_MODEL", "   \t ")
    monkeypatch.setenv("GEMINI_SEARCH_MODEL", "   ")

    loaded = config.get_settings(env_file=tmp_path / "missing.env")

    assert loaded.GEMINI_MODEL == "gemini-3.5-flash-lite"
    assert loaded.GEMINI_SEARCH_MODEL == "gemini-2.5-flash-lite"


def test_estimate_routing_models_have_defaults_and_ignore_blanks(tmp_path, monkeypatch):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")
    monkeypatch.setenv("SUPABASE_JWT_SECRET", "test-secret-only")
    names = ("GEMINI_COMPLEX_MODEL", "GEMINI_ROUTER_MODEL", "GEMINI_SEARCH_BACKUP_MODEL")
    monkeypatch.delenv("GEMINI_FREE_TIER", raising=False)
    expected = ["gemini-helium", "gemini-decision-2", "gemma-4-26b-a4b-it"]

    for value in (None, "  "):
        for name in names:
            monkeypatch.delenv(name, raising=False)
            if value is not None:
                monkeypatch.setenv(name, value)
        loaded = config.get_settings(env_file=tmp_path / "missing.env")
        assert [getattr(loaded, name) for name in names] == expected
        assert loaded.GEMINI_FREE_TIER is True

    monkeypatch.setenv("GEMINI_COMPLEX_MODEL", " custom ")
    monkeypatch.setenv("GEMINI_FREE_TIER", "false")
    loaded = config.get_settings(env_file=tmp_path / "missing.env")
    assert loaded.GEMINI_COMPLEX_MODEL == "custom"
    assert loaded.GEMINI_FREE_TIER is False


def test_gemini_model_and_search_model_strip_whitespace(tmp_path, monkeypatch):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")
    monkeypatch.setenv("SUPABASE_JWT_SECRET", "test-secret-only")
    monkeypatch.setenv("GEMINI_MODEL", "  custom-main-model  ")
    monkeypatch.setenv("GEMINI_SEARCH_MODEL", "  custom-search-model  ")

    loaded = config.get_settings(env_file=tmp_path / "missing.env")

    assert loaded.GEMINI_MODEL == "custom-main-model"
    assert loaded.GEMINI_SEARCH_MODEL == "custom-search-model"


def test_gemini_search_model_non_string_raises_configuration_error():
    with pytest.raises(Exception) as exc_info:
        config.Settings(
            SUPABASE_URL="https://example.supabase.co",
            SUPABASE_KEY="valid-key-placeholder",
            SUPABASE_JWT_SECRET="test-secret-only",
            GEMINI_MODEL=123,  # type: ignore[arg-type]
            GEMINI_SEARCH_MODEL=456,  # type: ignore[arg-type]
        )

    msg = str(exc_info.value)
    assert "GEMINI_MODEL must be a string" in msg
    assert "GEMINI_SEARCH_MODEL must be a string" in msg


@pytest.mark.parametrize(
    "field,val",
    [
        ("ESTIMATE_DAILY_CAP", "0"),
        ("ESTIMATE_DAILY_CAP", "-5"),
        ("ESTIMATE_PER_MINUTE", "0"),
        ("ESTIMATE_PER_MINUTE", "-1"),
        ("REVIEW_DAILY_CAP", "0"),
        ("REVIEW_DAILY_CAP", "-3"),
    ],
)
def test_estimate_caps_require_at_least_one(tmp_path, monkeypatch, field, val):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("SUPABASE_KEY", "valid-key-placeholder")
    monkeypatch.setenv("SUPABASE_JWT_SECRET", "test-secret-only")
    monkeypatch.setenv(field, val)

    with pytest.raises(config.ConfigurationError) as exc_info:
        config.get_settings(env_file=tmp_path / "missing.env")

    assert field in str(exc_info.value)


def test_env_example_lists_all_settings_fields():
    env_example = Path(__file__).resolve().parents[1] / ".env.example"
    defined_keys = set()
    for raw_line in env_example.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        defined_keys.add(line.split("=", 1)[0].strip())

    assert set(config.Settings.model_fields.keys()) == defined_keys
