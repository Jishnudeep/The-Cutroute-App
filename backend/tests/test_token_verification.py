from datetime import datetime, timedelta, timezone
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi import HTTPException
from jose import jwk, jwt
import pytest
from backend.config import settings
from backend.dependencies import clear_jwks_cache, verify_token


def generate_rsa_key_pair():
    priv = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    priv_pem = priv.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    ).decode("utf-8")
    pub_pem = priv.public_key().public_bytes(
        serialization.Encoding.PEM,
        serialization.PublicFormat.SubjectPublicKeyInfo,
    ).decode("utf-8")
    return priv_pem, pub_pem


@pytest.mark.asyncio
async def test_valid_hs256_token_passes():
    secret = settings.SUPABASE_JWT_SECRET
    token = jwt.encode(
        {"sub": "user-hs256", "aud": "authenticated", "exp": datetime.now(timezone.utc) + timedelta(hours=1)},
        secret,
        algorithm="HS256",
    )
    payload = await verify_token(token)
    assert payload["sub"] == "user-hs256"


@pytest.mark.asyncio
async def test_expired_hs256_token_fails():
    secret = settings.SUPABASE_JWT_SECRET
    token = jwt.encode(
        {"sub": "user-expired", "aud": "authenticated", "exp": datetime.now(timezone.utc) - timedelta(hours=1)},
        secret,
        algorithm="HS256",
    )
    with pytest.raises(HTTPException) as exc_info:
        await verify_token(token)
    assert exc_info.value.status_code == 401


@pytest.mark.asyncio
async def test_wrong_audience_fails():
    secret = settings.SUPABASE_JWT_SECRET
    token = jwt.encode(
        {"sub": "user-aud", "aud": "wrong-audience", "exp": datetime.now(timezone.utc) + timedelta(hours=1)},
        secret,
        algorithm="HS256",
    )
    with pytest.raises(HTTPException) as exc_info:
        await verify_token(token)
    assert exc_info.value.status_code == 401


@pytest.mark.asyncio
async def test_rs256_token_with_jwks_passes(monkeypatch):
    clear_jwks_cache()
    priv_pem, pub_pem = generate_rsa_key_pair()
    key_dict = jwk.RSAKey(key=pub_pem, algorithm="RS256").to_dict()
    key_dict["kid"] = "kid-rsa-1"

    jwks_url = "https://fake-jwks.supabase.co/jwks.json"
    monkeypatch.setattr(settings, "SUPABASE_JWKS_URL", jwks_url)

    token = jwt.encode(
        {"sub": "user-rs256", "aud": "authenticated", "exp": datetime.now(timezone.utc) + timedelta(hours=1)},
        priv_pem,
        algorithm="RS256",
        headers={"kid": "kid-rsa-1"},
    )

    class MockResponse:
        def __init__(self, data):
            self._data = data
        def json(self):
            return self._data
        def raise_for_status(self):
            pass

    async def mock_get(self, url, *args, **kwargs):
        assert url == jwks_url
        return MockResponse({"keys": [key_dict]})

    import httpx
    monkeypatch.setattr(httpx.AsyncClient, "get", mock_get)

    payload = await verify_token(token)
    assert payload["sub"] == "user-rs256"


@pytest.mark.asyncio
async def test_unknown_kid_triggers_refetch_passes_if_appeared_fails_if_absent(monkeypatch):
    clear_jwks_cache()
    priv_pem, pub_pem = generate_rsa_key_pair()
    key_dict = jwk.RSAKey(key=pub_pem, algorithm="RS256").to_dict()
    key_dict["kid"] = "kid-later"

    jwks_url = "https://fake-jwks.supabase.co/jwks.json"
    monkeypatch.setattr(settings, "SUPABASE_JWKS_URL", jwks_url)

    token = jwt.encode(
        {"sub": "user-refetch", "aud": "authenticated", "exp": datetime.now(timezone.utc) + timedelta(hours=1)},
        priv_pem,
        algorithm="RS256",
        headers={"kid": "kid-later"},
    )

    fetch_count = 0

    class MockResponse:
        def __init__(self, data):
            self._data = data
        def json(self):
            return self._data
        def raise_for_status(self):
            pass

    async def mock_get_appears_on_refetch(self, url, *args, **kwargs):
        nonlocal fetch_count
        fetch_count += 1
        if fetch_count == 1:
            return MockResponse({"keys": []})  # not present on first fetch
        return MockResponse({"keys": [key_dict]})  # appears on refetch

    import httpx
    monkeypatch.setattr(httpx.AsyncClient, "get", mock_get_appears_on_refetch)

    payload = await verify_token(token)
    assert payload["sub"] == "user-refetch"
    assert fetch_count == 2

    # Now test if key is still absent after refetch, raises 401
    clear_jwks_cache()
    fetch_count = 0

    async def mock_get_always_empty(self, url, *args, **kwargs):
        nonlocal fetch_count
        fetch_count += 1
        return MockResponse({"keys": []})

    monkeypatch.setattr(httpx.AsyncClient, "get", mock_get_always_empty)

    with pytest.raises(HTTPException) as exc_info:
        await verify_token(token)
    assert exc_info.value.status_code == 401
    assert fetch_count == 2  # initial fetch + 1 refetch
