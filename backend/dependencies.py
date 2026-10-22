from fastapi import Header, HTTPException, status, Depends
from jose import jwt, JWTError
from supabase import acreate_client, AsyncClient
from supabase.lib.client_options import AsyncClientOptions
from .config import settings
from .database import url as supabase_url, key as supabase_anon_key

import logging

logger = logging.getLogger("cutroute.dependencies")

async def get_token_payload(authorization: str = Header(...)) -> dict:
    if not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED, 
            detail="Invalid authorization header format"
        )
    token = authorization.replace("Bearer ", "")
    try:
        payload = jwt.decode(
            token, 
            settings.SUPABASE_JWT_SECRET, 
            algorithms=["HS256"], 
            audience="authenticated"
        )
        user_id = payload.get("sub")
        if user_id is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED, 
                detail="Could not validate credentials"
            )
        return {"payload": payload, "token": token, "user_id": user_id}
    except JWTError as e:
        logger.warning("Token validation failed: %s", str(e))
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Could not validate credentials"
        )

async def get_current_user(token_data: dict = Depends(get_token_payload)) -> dict[str, str]:
    return {"user_id": token_data["user_id"]}

async def get_supabase_client(token_data: dict = Depends(get_token_payload)) -> AsyncClient:
    options = AsyncClientOptions(
        headers={"Authorization": f"Bearer {token_data['token']}"}
    )
    client: AsyncClient = await acreate_client(
        supabase_url,
        supabase_anon_key,
        options=options
    )
    return client
