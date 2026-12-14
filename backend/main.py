import logging
import os
from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from postgrest.exceptions import APIError
from backend.config import settings
from backend.routers import auth, cardio, exercises, meals, profiles, reviews, routines, weight, workouts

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
if settings.CORS_ALLOW_ORIGINS:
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

# Postgres error codes that are the caller's fault, mapped to a status and a plain message.
# Database messages are logged, never returned.
_DB_CLIENT_ERRORS: dict[str, tuple[int, str]] = {
    "22P02": (422, "A value or identifier has the wrong format."),
    "23505": (409, "That already exists."),
    "23503": (422, "That refers to something that does not exist."),
    "23514": (422, "A value is outside the allowed range or list."),
    "23502": (422, "A required value is missing."),
}


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(
    request: Request, exc: RequestValidationError
) -> JSONResponse:
    errors = [
        {
            "type": err["type"],
            "loc": list(err["loc"]),
            "msg": err["msg"],
        }
        for err in exc.errors()
    ]
    return JSONResponse(
        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        content={"detail": errors},
    )


@app.exception_handler(APIError)
async def postgrest_error_handler(request: Request | None, exc: APIError) -> JSONResponse:
    status, detail = _DB_CLIENT_ERRORS.get(
        exc.code or "", (500, "Something went wrong. Please try again.")
    )
    log = logger.warning if status < 500 else logger.error
    log("Database error %s -> HTTP %s: %s", exc.code, status, exc.message)
    return JSONResponse(status_code=status, content={"detail": detail})


app.include_router(auth.router)
app.include_router(profiles.router)
app.include_router(weight.router)
app.include_router(exercises.router)
app.include_router(routines.router)
app.include_router(workouts.router)
app.include_router(meals.router)
app.include_router(cardio.router)
app.include_router(reviews.router)


@app.get("/")
def read_root():
    return {"status": "ok", "message": "CutRoute API is running"}


@app.get("/health")
def health():
    return {"status": "ok"}
