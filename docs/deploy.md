# CutRoute Backend Deployment Guide

## 1. Hosting Choice & Justification

**Recommended Platform:** Render (Web Service) or Google Cloud Run / Railway.
- **Why Render / Cloud Run:**
  - Standard container support via Dockerfile.
  - Native HTTPS with automatic TLS certificate provisioning.
  - Generous free or low-cost hobby tiers suitable for CutRoute API.
  - Managed environment variables / secret store (ensures secrets never enter source control).
  - Built-in health check routing (`/health`).

## 2. Container Build & Run

### Build from Repo Root:
```bash
docker build -f backend/Dockerfile -t cutroute-backend .
```

### Run Locally:
```bash
docker run -p 8000:8000 \
  -e PORT=8000 \
  -e SUPABASE_URL="https://ryycjqqfralolbshuaru.supabase.co" \
  -e SUPABASE_KEY="<anon_or_service_key>" \
  -e SUPABASE_JWKS_URL="https://ryycjqqfralolbshuaru.supabase.co/auth/v1/.well-known/jwks.json" \
  -e CORS_ALLOW_ORIGINS="http://localhost:8000,http://10.0.2.2:8000" \
  cutroute-backend
```

## 3. Environment Variables & Secrets

Configure the following variables in the hosting provider dashboard:
- `PORT`: Provided automatically by the host (defaults to `8000`).
- `SUPABASE_URL`: `https://ryycjqqfralolbshuaru.supabase.co` (required).
- `SUPABASE_KEY`: Supabase anon public key (required).
- Token verifier (required — set at least one of `SUPABASE_JWKS_URL` or `SUPABASE_JWT_SECRET`):
  - `SUPABASE_JWKS_URL`: `https://ryycjqqfralolbshuaru.supabase.co/auth/v1/.well-known/jwks.json` (must be `https`; for ES256/RS256 JWT verification).
  - `SUPABASE_JWT_SECRET`: Supabase HS256 JWT secret (if HS256).
- `GEMINI_API_KEY`: Google Gemini API key (for Plan 2 AI features).
- `CORS_ALLOW_ORIGINS`: Comma-separated list of allowed origins.

## 4. Health Check & Cold Start

- Health check endpoint: `GET /health` (returns `{"status": "ok"}` with HTTP 200, no authentication required).
- Cold start:
  - Free tier services (e.g. Render Web Service) spin down after inactivity. Expected cold start is ~30–50s on initial wake-up.
  - On container-based serverless like Google Cloud Run, cold start is typically 2–5s.
