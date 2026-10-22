from fastapi import APIRouter, Depends
from supabase import AsyncClient
from backend.schemas.auth import UserCreate, UserLogin, TokenResponse, RefreshRequest
from backend.services import auth_service
from backend.dependencies import get_supabase_client

router = APIRouter(prefix="/api/auth", tags=["auth"])

@router.post("/signup", response_model=TokenResponse)
async def signup(user: UserCreate):
    return await auth_service.sign_up(user)

@router.post("/signin", response_model=TokenResponse)
async def signin(user: UserLogin):
    return await auth_service.sign_in(user)

@router.post("/refresh", response_model=TokenResponse)
async def refresh_token(request: RefreshRequest):
    return await auth_service.refresh(request.refresh_token)

@router.post("/signout")
async def signout(supabase_client: AsyncClient = Depends(get_supabase_client)):
    return await auth_service.sign_out(supabase_client)
