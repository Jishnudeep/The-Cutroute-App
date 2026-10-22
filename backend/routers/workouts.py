import calendar
import logging
from datetime import datetime, timedelta, timezone
from fastapi import APIRouter, Depends, HTTPException, status
from supabase import AsyncClient

from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.workouts import (
    WorkoutSessionCreate, 
    WorkoutSessionResponse, 
    WorkoutSetCreate, 
    WorkoutSetResponse,
    WorkoutFeedbackCreate,
    WorkoutFeedbackResponse,
    MuscleRecoveryStateResponse
)
from backend.services.recovery_service import (
    BASE_RECOVERY_HOURS,
    calculate_recovery_hours
)

logger = logging.getLogger("cutroute.workouts")

router = APIRouter(prefix="/api/workouts", tags=["workouts"])

def parse_datetime(dt_str: str) -> datetime:
    """Parse datetime string to a timezone-aware UTC datetime."""
    clean_str = dt_str.replace("Z", "+00:00")
    try:
        dt = datetime.fromisoformat(clean_str)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        else:
            dt = dt.astimezone(timezone.utc)
        return dt
    except Exception as e:
        logger.error("Failed to parse datetime '%s': %s", dt_str, str(e))
        raise ValueError(f"Invalid datetime format: {dt_str}") from e

@router.post("/start", response_model=WorkoutSessionResponse)
async def start_workout(
    payload: WorkoutSessionCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = {"user_id": user_id, "status": "in_progress"}
    if payload.routine_id:
        data["routine_id"] = payload.routine_id
    if payload.start_time:
        data["start_time"] = payload.start_time.isoformat()
    else:
        # H6: timezone-aware UTC
        data["start_time"] = datetime.now(tz=timezone.utc).isoformat()
        
    res = await supabase_client.table("workout_sessions").insert(data).execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Failed to start workout")
    return res.data[0]

@router.post("/{id}/sets", response_model=WorkoutSetResponse)
async def log_set(
    id: str, 
    payload: WorkoutSetCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = payload.model_dump()
    data["user_id"] = user_id
    data["session_id"] = id
    res = await supabase_client.table("workout_sets_logged").insert(data).execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Failed to log set")
    return res.data[0]

@router.put("/{id}/finish", response_model=WorkoutSessionResponse)
async def finish_workout(
    id: str, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = {
        "status": "completed",
        # H6: timezone-aware UTC
        "end_time": datetime.now(tz=timezone.utc).isoformat()
    }
    res = await supabase_client.table("workout_sessions").update(data).eq("id", id).eq("user_id", user_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Workout not found")
    return res.data[0]

@router.get("/history", response_model=list[WorkoutSessionResponse])
async def get_workout_history(
    days: int = 30, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    # H6: timezone-aware UTC
    start_date = (datetime.now(tz=timezone.utc) - timedelta(days=days)).isoformat()
    res = await supabase_client.table("workout_sessions").select("*").eq("user_id", user_id).gte("start_time", start_date).order("start_time", desc=True).execute()
    return res.data

@router.get("/calendar")
async def get_workout_calendar(
    month: str, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    
    # H5: Validate month format YYYY-MM
    try:
        dt = datetime.strptime(month, "%Y-%m")
    except ValueError as e:
        raise HTTPException(status_code=400, detail="Invalid month format. Expected YYYY-MM") from e
    
    # H4: Compute last day of the month dynamically
    last_day = calendar.monthrange(dt.year, dt.month)[1]
    
    start_time = f"{month}-01T00:00:00Z"
    end_time = f"{month}-{last_day:02d}T23:59:59Z"
    
    res = await supabase_client.table("workout_sessions").select("start_time").eq("user_id", user_id).gte("start_time", start_time).lte("start_time", end_time).execute()
    dates = set([d["start_time"].split("T")[0] for d in res.data])
    return {"dates": list(dates)}

@router.get("/previous/{routine_id}")
async def get_previous_workout(
    routine_id: str, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    res = await supabase_client.table("workout_sessions").select("*, workout_sets_logged(*)").eq("routine_id", routine_id).eq("user_id", user_id).eq("status", "completed").order("start_time", desc=True).limit(1).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="No previous session found")
    return res.data[0]

@router.post("/{id}/feedback", response_model=WorkoutFeedbackResponse)
async def submit_workout_feedback(
    id: str, 
    payload: WorkoutFeedbackCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    
    # 1. Store feedback
    feedback_data = {
        "session_id": id,
        "user_id": user_id,
        "rpe": payload.rpe,
        "rpe_descriptor": payload.rpe_descriptor,
        "private_note": payload.private_note,
        "affected_muscle_groups": payload.affected_muscle_groups
    }
    fb_res = await supabase_client.table("workout_feedback").insert(feedback_data).execute()
    if not fb_res.data:
        raise HTTPException(status_code=400, detail="Failed to save workout feedback")
        
    # 2. Mark session completed if not already (H6: timezone-aware UTC)
    now = datetime.now(tz=timezone.utc)
    await supabase_client.table("workout_sessions").update({
        "status": "completed",
        "end_time": now.isoformat()
    }).eq("id", id).eq("user_id", user_id).execute()
    
    # 3. Update recovery clocks for each affected muscle
    for muscle in payload.affected_muscle_groups:
        muscle_key = muscle.lower().strip()
        
        # M4: Delegated to recovery_service
        effective_hours, full_recovery_at = calculate_recovery_hours(muscle_key, payload.rpe)
        base_hours = BASE_RECOVERY_HOURS.get(muscle_key, 48)
        
        recovery_entry = {
            "user_id": user_id,
            "muscle_group": muscle_key,
            "last_session_id": id,
            "last_trained_at": now.isoformat(),
            "last_rpe": payload.rpe,
            "full_recovery_at": full_recovery_at.isoformat(),
            "base_recovery_hours": base_hours,
            "effective_recovery_hours": effective_hours,
            "updated_at": now.isoformat()
        }
        await supabase_client.table("muscle_recovery_state").upsert(recovery_entry, on_conflict="user_id,muscle_group").execute()
        
    return fb_res.data[0]

@router.get("/recovery", response_model=list[MuscleRecoveryStateResponse])
async def get_muscle_recovery(
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    
    res = await supabase_client.table("muscle_recovery_state").select("*").eq("user_id", user_id).execute()
    existing_states = {row["muscle_group"]: row for row in res.data} if (res.data is not None) else {}
    
    # H6: timezone-aware UTC
    now = datetime.now(tz=timezone.utc)
    all_muscles = list(BASE_RECOVERY_HOURS.keys())
    response_list = []
    
    for muscle in all_muscles:
        if muscle in existing_states:
            state = existing_states[muscle]
            try:
                last_trained_at = parse_datetime(state["last_trained_at"])
                full_recovery_at = parse_datetime(state["full_recovery_at"])
                created_at = parse_datetime(state["created_at"])
                updated_at = parse_datetime(state["updated_at"])
            except ValueError as e:
                # M3: Raise value error on database corruption, but log it properly
                logger.error("Database recovery data corrupted for user %s: %s", user_id, str(e))
                raise HTTPException(
                    status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                    detail="Database recovery timestamps are corrupted"
                ) from e
            
            total_duration = (full_recovery_at - last_trained_at).total_seconds()
            if total_duration <= 0:
                pct = 100.0
            else:
                elapsed = (now - last_trained_at).total_seconds()
                pct = min(100.0, max(0.0, (elapsed / total_duration) * 100.0))
                
            response_list.append({
                "id": state["id"],
                "user_id": user_id,
                "muscle_group": muscle,
                "last_session_id": state["last_session_id"],
                "last_trained_at": last_trained_at,
                "last_rpe": state["last_rpe"],
                "full_recovery_at": full_recovery_at,
                "base_recovery_hours": state["base_recovery_hours"],
                "effective_recovery_hours": float(state["effective_recovery_hours"]),
                "recovery_pct": pct,
                "created_at": created_at,
                "updated_at": updated_at
            })
        else:
            response_list.append({
                "user_id": user_id,
                "muscle_group": muscle,
                "base_recovery_hours": BASE_RECOVERY_HOURS[muscle],
                "effective_recovery_hours": float(BASE_RECOVERY_HOURS[muscle]),
                "recovery_pct": 100.0
            })
            
    return response_list
