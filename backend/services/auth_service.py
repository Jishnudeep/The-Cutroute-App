import logging
from supabase import AsyncClient
from backend.database import get_anon_client
from backend.schemas.auth import UserCreate, UserLogin, TokenResponse
from fastapi import HTTPException, status

logger = logging.getLogger("cutroute.auth")

async def sign_up(user: UserCreate) -> TokenResponse:
    try:
        client = await get_anon_client()
        res = await client.auth.sign_up({"email": user.email, "password": user.password})
        if res.session:
            return TokenResponse(
                access_token=res.session.access_token,
                refresh_token=res.session.refresh_token
            )
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Signup failed, check email or credentials.")
    except HTTPException:
        raise
    except Exception as e:
        logger.error("Signup error: %s", str(e))
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST, 
            detail="Registration failed. Please check your credentials or try another email."
        )

async def sign_in(user: UserLogin) -> TokenResponse:
    try:
        client = await get_anon_client()
        res = await client.auth.sign_in_with_password({"email": user.email, "password": user.password})
        if res.session:
            return TokenResponse(
                access_token=res.session.access_token,
                refresh_token=res.session.refresh_token
            )
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid credentials.")
    except HTTPException:
        raise
    except Exception as e:
        logger.error("Signin error: %s", str(e))
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED, 
            detail="Invalid email or password."
        )

async def refresh(refresh_token: str) -> TokenResponse:
    try:
        client = await get_anon_client()
        res = await client.auth.refresh_session(refresh_token)
        if res.session:
            return TokenResponse(
                access_token=res.session.access_token,
                refresh_token=res.session.refresh_token
            )
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid refresh token.")
    except HTTPException:
        raise
    except Exception as e:
        logger.error("Token refresh error: %s", str(e))
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED, 
            detail="Session could not be refreshed. Please sign in again."
        )

async def sign_out(client: AsyncClient):
    try:
        await client.auth.sign_out()
    except Exception as e:
        logger.warning("Sign out error swallowed: %s", str(e))
    return {"message": "Successfully signed out"}
