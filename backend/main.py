import logging
import os
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from backend.config import settings
from backend.routers import auth, cardio, exercises, meals, profiles, routines, weight, workouts

# Configure standard logging
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s - %(name)s - %(levelname)s - %(message)s"
)
logger = logging.getLogger("cutroute")

app = FastAPI(title="CutRoute API")

DEFAULT_ORIGINS = [
    "http://localhost",
    "http://localhost:8000",
    "http://localhost:3000",
    "http://localhost:5000",
    "http://127.0.0.1",
    "http://127.0.0.1:8000",
    "http://127.0.0.1:3000",
    "http://127.0.0.1:5000",
]

env_origins = None
if settings and getattr(settings, "CORS_ALLOW_ORIGINS", None):
    env_origins = [o.strip() for o in settings.CORS_ALLOW_ORIGINS.split(",") if o.strip()]
elif os.getenv("CORS_ALLOW_ORIGINS"):
    env_origins = [o.strip() for o in os.environ["CORS_ALLOW_ORIGINS"].split(",") if o.strip()]

allowed_origins = list(set(DEFAULT_ORIGINS + (env_origins or [])))

# Safe CORS configuration allowing credentials with local origins
app.add_middleware(
    CORSMiddleware,
    allow_origins=allowed_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(profiles.router)
app.include_router(weight.router)
app.include_router(exercises.router)
app.include_router(routines.router)
app.include_router(workouts.router)
app.include_router(meals.router)
app.include_router(cardio.router)


@app.get("/")
def read_root():
    return {"status": "ok", "message": "CutRoute API is running"}


@app.get("/health")
def health():
    return {"status": "ok"}
