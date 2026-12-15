from supabase import acreate_client, AsyncClient
from .config import settings


def get_supabase_url() -> str:
    return settings.SUPABASE_URL


def get_supabase_key() -> str:
    return settings.SUPABASE_KEY


url: str = get_supabase_url()
key: str = get_supabase_key()


async def new_anon_client() -> AsyncClient:
    """Builds a fresh async anonymous Supabase client per call."""
    return await acreate_client(get_supabase_url(), get_supabase_key())
