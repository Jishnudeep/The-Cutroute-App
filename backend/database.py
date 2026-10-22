from supabase import acreate_client, AsyncClient
from .config import settings

url: str = settings.SUPABASE_URL
key: str = settings.SUPABASE_KEY

# Lazy initialization of the global async anonymous client
_anon_client: AsyncClient | None = None

async def get_anon_client() -> AsyncClient:
    global _anon_client
    if _anon_client is None:
        _anon_client = await acreate_client(url, key)
    return _anon_client
