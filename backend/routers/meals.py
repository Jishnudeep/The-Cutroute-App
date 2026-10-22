from fastapi import APIRouter, Depends, HTTPException
from supabase import AsyncClient
from backend.dependencies import get_current_user, get_supabase_client
from backend.schemas.meals import MealCreate, MealResponse

router = APIRouter(prefix="/api/meals", tags=["meals"])

@router.post("", response_model=MealResponse)
async def log_meal(
    payload: MealCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = payload.model_dump()
    data["user_id"] = user_id
    data["date"] = str(data["date"])
    res = await supabase_client.table("meals").insert(data).execute()
    if not res.data:
        raise HTTPException(status_code=400, detail="Failed to log meal")
    return res.data[0]

@router.get("", response_model=list[MealResponse])
async def get_meals(
    date: str, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    res = await supabase_client.table("meals").select("*").eq("user_id", user_id).eq("date", date).execute()
    return res.data

@router.put("/{id}", response_model=MealResponse)
async def update_meal(
    id: str, 
    payload: MealCreate, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    data = payload.model_dump(exclude_unset=True)
    if "date" in data:
        data["date"] = str(data["date"])
    res = await supabase_client.table("meals").update(data).eq("id", id).eq("user_id", user_id).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Meal not found")
    return res.data[0]

@router.delete("/{id}")
async def delete_meal(
    id: str, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    await supabase_client.table("meals").delete().eq("id", id).eq("user_id", user_id).execute()
    return {"message": "Meal successfully deleted"}

@router.get("/summary")
async def get_daily_summary(
    date: str, 
    current_user: dict = Depends(get_current_user),
    supabase_client: AsyncClient = Depends(get_supabase_client)
):
    user_id = current_user["user_id"]
    
    profile_res = await supabase_client.table("profiles").select(
        "daily_calorie_target, daily_protein_target_g, daily_carbs_target_g, daily_fat_target_g"
    ).eq("id", user_id).execute()
    if not profile_res.data:
        raise HTTPException(status_code=404, detail="Profile not found")
    targets = profile_res.data[0]

    meals_res = await supabase_client.table("meals").select("*").eq("user_id", user_id).eq("date", date).execute()
    
    total_cals = sum([m.get("calories", 0) for m in meals_res.data])
    total_protein = sum([m.get("protein_g", 0) for m in meals_res.data if m.get("protein_g")])
    total_carbs = sum([m.get("carbs_g", 0) for m in meals_res.data if m.get("carbs_g")])
    total_fat = sum([m.get("fat_g", 0) for m in meals_res.data if m.get("fat_g")])
    
    return {
        "targets": targets,
        "consumed": {
            "calories": total_cals,
            "protein_g": total_protein,
            "carbs_g": total_carbs,
            "fat_g": total_fat
        }
    }
