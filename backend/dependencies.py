import logging
import time
from fastapi import Depends, Header, HTTPException, status
import httpx
from jose import JWTError, jwt
from supabase import AsyncClient, acreate_client
from supabase.lib.client_options import AsyncClientOptions
from .config import settings
from .database import get_supabase_key, get_supabase_url

logger = logging.getLogger("cutroute.dependencies")

_jwks_cache: dict[str, dict] = {}
_jwks_fetched_at: float = 0.0
JWKS_CACHE_TTL_SECONDS = 600  # 10 minutes


def clear_jwks_cache() -> None:
    """Clears the cached JWKS keys (useful in tests and key rotation)."""
    global _jwks_cache, _jwks_fetched_at
    _jwks_cache = {}
    _jwks_fetched_at = 0.0


async def _fetch_jwks(jwks_url: str) -> dict[str, dict]:
    global _jwks_cache, _jwks_fetched_at
    async with httpx.AsyncClient() as client:
        res = await client.get(jwks_url)
        res.raise_for_status()
        data = res.json()
        keys = data.get("keys", [])
        new_cache = {}
        for k in keys:
            kid = k.get("kid")
            if kid:
                new_cache[kid] = k
        _jwks_cache = new_cache
        _jwks_fetched_at = time.time()
        return _jwks_cache


async def _get_jwk_key(kid: str | None, jwks_url: str) -> dict:
    global _jwks_cache, _jwks_fetched_at
    now = time.time()
    is_expired = (now - _jwks_fetched_at) > JWKS_CACHE_TTL_SECONDS
    if not _jwks_cache or is_expired:
        await _fetch_jwks(jwks_url)

    if kid and kid in _jwks_cache:
        return _jwks_cache[kid]

    # Token has unknown kid; refetch once from JWKS URL
    await _fetch_jwks(jwks_url)
    if kid and kid in _jwks_cache:
        return _jwks_cache[kid]

    if not kid and len(_jwks_cache) == 1:
        return next(iter(_jwks_cache.values()))

    raise HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Could not validate credentials",
    )


async def verify_token(token: str) -> dict:
    """Verifies a JWT token using HS256 (via secret) or RS256/ES256 (via JWKS)."""
    try:
        unverified_header = jwt.get_unverified_header(token)
        alg = unverified_header.get("alg")
        kid = unverified_header.get("kid")

        if alg == "HS256":
            if not settings.SUPABASE_JWT_SECRET:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Could not validate credentials",
                )
            payload = jwt.decode(
                token,
                settings.SUPABASE_JWT_SECRET,
                algorithms=["HS256"],
                audience="authenticated",
            )
        elif alg in ("RS256", "ES256"):
            if not settings.SUPABASE_JWKS_URL:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Could not validate credentials",
                )
            key_dict = await _get_jwk_key(kid, settings.SUPABASE_JWKS_URL)
            payload = jwt.decode(
                token,
                key_dict,
                algorithms=[alg],
                audience="authenticated",
            )
        else:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Could not validate credentials",
            )

        user_id = payload.get("sub")
        if user_id is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Could not validate credentials",
            )
        return payload
    except HTTPException:
        raise
    except (JWTError, Exception) as e:
        logger.warning("Token verification failed: %s", str(e))
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Could not validate credentials",
        )


async def get_token_payload(authorization: str | None = Header(default=None)) -> dict:
    if not authorization or not authorization.strip():
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Not signed in.",
        )
    if not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authorization header format",
        )
    token = authorization.replace("Bearer ", "")
    payload = await verify_token(token)
    return {"payload": payload, "token": token, "user_id": payload["sub"]}


async def get_current_user(token_data: dict = Depends(get_token_payload)) -> dict[str, str]:
    return {
        "user_id": token_data["user_id"],
        "email": token_data["payload"].get("email", ""),
    }


async def get_supabase_client(token_data: dict = Depends(get_token_payload)) -> AsyncClient:
    options = AsyncClientOptions(
        headers={"Authorization": f"Bearer {token_data['token']}"}
    )
    client: AsyncClient = await acreate_client(
        get_supabase_url(),
        get_supabase_key(),
        options=options,
    )
    return client
