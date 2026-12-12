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


def test_settings_is_never_none():
    assert config.settings is not None
    assert isinstance(config.settings, config.Settings)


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
    for fragment in (fake_secret, "STARTUP_SECRET", "XYZ", "999"):
        assert fragment not in combined_output
