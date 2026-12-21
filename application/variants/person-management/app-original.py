from fastapi import FastAPI, HTTPException, Depends
from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse
from pydantic import BaseModel
from typing import List, Optional
import asyncpg
from datetime import datetime
import os
from contextlib import asynccontextmanager

# Database connection pool
db_pool = None

# Database URL configuration
DATABASE_URL = os.environ["DATABASE_URL"]

# Pydantic models
class Person(BaseModel):
    id: Optional[int] = None
    first_name: str
    last_name: str
    email: str
    age: int
    gender: str
    phone: Optional[str] = None
    zip_code: Optional[str] = None

class PersonCreate(BaseModel):
    first_name: str
    last_name: str
    email: str
    age: int
    gender: str
    phone: Optional[str] = None
    zip_code: Optional[str] = None

class BulkDeleteRequest(BaseModel):
    ids: List[int]

# Lifespan context manager for startup/shutdown
@asynccontextmanager
async def lifespan(app: FastAPI):
    # Startup
    global db_pool
    db_pool = await asyncpg.create_pool(
        DATABASE_URL,
        min_size=2,
        max_size=10
    )
    
    # Create table if not exists
    async with db_pool.acquire() as conn:
        await conn.execute("""
            CREATE TABLE IF NOT EXISTS persons (
                id SERIAL PRIMARY KEY,
                first_name VARCHAR(255) NOT NULL,
                last_name VARCHAR(255) NOT NULL,
                email VARCHAR(255) NOT NULL UNIQUE,
                age INTEGER NOT NULL,
                gender VARCHAR(50) NOT NULL,
                phone VARCHAR(50),
                zip_code VARCHAR(20)
            )
        """)
    
    yield
    
    # Shutdown
    await db_pool.close()

app = FastAPI(title="Person Management API", lifespan=lifespan)

# Dependency to get database connection
async def get_db():
    async with db_pool.acquire() as conn:
        yield conn

# API Endpoints

@app.get("/api/health")
def health_check():
    """Health check endpoint"""
    return {"status": "healthy", "timestamp": datetime.utcnow()}


@app.get("/api/persons", response_model=List[Person])
async def get_all_persons(conn=Depends(get_db)):
    """Get all persons"""
    rows = await conn.fetch("SELECT * FROM persons ORDER BY id")
    return [dict(row) for row in rows]


@app.get("/api/persons/{person_id}", response_model=Person)
async def get_person(person_id: int, conn=Depends(get_db)):
    """Get a specific person by ID"""
    row = await conn.fetchrow("SELECT * FROM persons WHERE id = $1", person_id)
    if not row:
        raise HTTPException(status_code=404, detail="Person not found")
    return dict(row)

@app.post("/api/persons", response_model=Person)
async def create_person(person: PersonCreate, conn=Depends(get_db)):
    """Create a new person"""
    try:
        row = await conn.fetchrow(
            """
            INSERT INTO persons (first_name, last_name, email, age, gender, phone, zip_code)
            VALUES ($1, $2, $3, $4, $5, $6, $7)
            RETURNING *
            """,
            person.first_name, person.last_name, person.email, person.age, 
            person.gender, person.phone, person.zip_code
        )
        return dict(row)
    except asyncpg.UniqueViolationError:
        raise HTTPException(status_code=400, detail="Email already exists")

@app.post("/api/persons/bulk", response_model=List[Person])
async def create_bulk_persons(count: int = 10, conn=Depends(get_db)):
    """Create multiple persons at once with generated data"""
    if count < 1 or count > 100:
        raise HTTPException(status_code=400, detail="Count must be between 1 and 100")
    
    import random
    first_names = ["John", "Jane", "Michael", "Sarah", "David", "Emma", "Chris", "Lisa", "Daniel", "Anna"]
    last_names = ["Smith", "Johnson", "Williams", "Brown", "Jones", "Garcia", "Miller", "Davis", "Rodriguez", "Martinez"]
    genders = ["Male", "Female", "Other", "Prefer not to say"]
    
    persons = []
    async with conn.transaction():
        for i in range(count):
            try:
                first_name = random.choice(first_names)
                last_name = random.choice(last_names)
                gender = random.choice(genders)
                zip_code = f"{random.randint(10000, 99999)}"
                
                row = await conn.fetchrow(
                    """
                    INSERT INTO persons (first_name, last_name, email, age, gender, phone, zip_code)
                    VALUES ($1, $2, $3, $4, $5, $6, $7)
                    RETURNING *
                    """,
                    first_name,
                    last_name,
                    f"{first_name.lower()}.{last_name.lower()}{i+1}_{os.urandom(4).hex()}@example.com",
                    20 + (i % 50),
                    gender,
                    f"+1-555-{1000+i:04d}",
                    zip_code
                )
                persons.append(dict(row))
            except asyncpg.UniqueViolationError:
                continue
    
    return persons

@app.put("/api/persons/{person_id}", response_model=Person)
async def update_person(person_id: int, person: PersonCreate, conn=Depends(get_db)):
    """Update an existing person"""
    try:
        row = await conn.fetchrow(
            """
            UPDATE persons
            SET first_name = $1, last_name = $2, email = $3, age = $4, gender = $5, phone = $6, zip_code = $7
            WHERE id = $8
            RETURNING *
            """,
            person.first_name, person.last_name, person.email, person.age, 
            person.gender, person.phone, person.zip_code, person_id
        )
        if not row:
            raise HTTPException(status_code=404, detail="Person not found")
        return dict(row)
    except asyncpg.UniqueViolationError:
        raise HTTPException(status_code=400, detail="Email already exists")

@app.delete("/api/persons/{person_id}")
async def delete_person(person_id: int, conn=Depends(get_db)):
    """Delete a person"""
    result = await conn.execute("DELETE FROM persons WHERE id = $1", person_id)
    if result == "DELETE 0":
        raise HTTPException(status_code=404, detail="Person not found")
    return {"message": "Person deleted successfully"}

@app.post("/api/persons/bulk-delete")
async def bulk_delete_persons(request: BulkDeleteRequest, conn=Depends(get_db)):
    """Delete multiple persons by their IDs"""
    if not request.ids:
        raise HTTPException(status_code=400, detail="No IDs provided")
    
    result = await conn.execute(
        "DELETE FROM persons WHERE id = ANY($1::int[])",
        request.ids
    )
    
    deleted_count = int(result.split()[-1])
    return {
        "message": f"Deleted {deleted_count} person(s)",
        "deleted_count": deleted_count
    }

# Mount static files and serve frontend
app.mount("/static", StaticFiles(directory="static"), name="static")

@app.get("/")
async def read_root():
    """Serve the frontend HTML"""
    return FileResponse("static/index.html")