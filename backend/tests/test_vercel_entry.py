"""The files Vercel reads at the project root must keep pointing at the real server."""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_entry_point_is_the_real_app():
    import index
    from backend.main import app

    assert index.app is app


def test_vercel_runs_the_entry_point_next_to_the_database():
    config = json.loads((ROOT / "vercel.json").read_text(encoding="utf-8"))

    assert config["regions"] == ["icn1"]
    assert all((ROOT / path).is_file() for path in config["functions"])


def test_root_requirements_match_the_server_list():
    # Vercel only reads the root file and cannot follow a `-r` line, so it is a copy.
    root = (ROOT / "requirements.txt").read_text(encoding="utf-8")
    backend = (ROOT / "backend" / "requirements.txt").read_text(encoding="utf-8")

    assert root == backend, "Run: cp backend/requirements.txt requirements.txt"
