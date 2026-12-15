import json
import logging
from pathlib import Path
from supabase import AsyncClient

logger = logging.getLogger("cutroute.exercises")


def name_key(name: str) -> str:
    """Normalizes an exercise name: trims, collapses inner whitespace, and casefolds."""
    return " ".join(name.strip().split()).casefold()


async def seed_starter_exercises(supabase_client: AsyncClient, user_id: str) -> None:
    """Seeds the starter exercise catalog into exercises table for a new user."""
    json_path = Path(__file__).parent.parent / "data" / "starter_exercises.json"
    if not json_path.exists():
        logger.warning("starter_exercises.json not found at %s", json_path)
        return

    try:
        with open(json_path, "r", encoding="utf-8") as f:
            starter_list = json.load(f)

        rows = []
        for item in starter_list:
            name = item["name"]
            rows.append({
                "user_id": user_id,
                "name": name,
                "name_key": name_key(name),
                "muscle_group": item["muscle_group"],
                "equipment": item.get("equipment"),
                "is_archived": False,
            })

        if rows:
            await supabase_client.table("exercises").insert(rows).execute()
    except Exception as e:
        logger.error("Failed to seed starter exercises for user %s: %s", user_id, str(e))
