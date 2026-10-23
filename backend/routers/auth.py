from fastapi import APIRouter, Depends, Response, status
from supabase import AsyncClient
from backend.dependencies import get_supabase_client
from backend.schemas.auth import (
    ConfirmationResponse,
    RefreshRequest,
    TokenResponse,
    UserCreate,
    UserLogin,
)
from backend.services import auth_service

router = APIRouter(prefix="/api/auth", tags=["auth"])


@router.post("/signup", response_model=TokenResponse | ConfirmationResponse)
async def signup(user: UserCreate, response: Response):
    result = await auth_service.sign_up(user)
    if isinstance(result, dict) and result.get("status") == "confirmation_required":
        response.status_code = status.HTTP_202_ACCEPTED
        return ConfirmationResponse(status="confirmation_required")
    return result


@router.post("/signin", response_model=TokenResponse)
async def signin(user: UserLogin):
    return await auth_service.sign_in(user)


@router.post("/refresh", response_model=TokenResponse)
async def refresh_token(request: RefreshRequest):
    return await auth_service.refresh(request.refresh_token)


@router.post("/signout", status_code=status.HTTP_204_NO_CONTENT)
async def signout(supabase_client: AsyncClient = Depends(get_supabase_client)):
    await auth_service.sign_out(supabase_client)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
