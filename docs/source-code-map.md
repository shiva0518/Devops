# Uploaded source-code map

The supplied archive `fastapi-postgres-app-main.zip` contained:

- `main.py` + `static/index.html`: basic item CRUD.
- `multi_item_delete_v2.py` + `multi_item_delete_v2.html`: item CRUD with bulk-delete endpoint.
- `multi_user_with_gender_location_v3.py` + `multi_user_with_gender_location_v3.html`: person management with gender, phone, ZIP code and bulk operations.
- `Dockerfile`, `docker-compose.yml`, `requirements.txt` and a Kubernetes manifest.

The active application deployed by this repository is the Person Management v3 variant. The source frontend is placed in `application/web/index.html`; the FastAPI API is placed in `application/app/main.py` with static-file serving removed so the web and API tiers are separated; PostgreSQL schema is provided in `application/db/init.sql`.

The two item CRUD variants are retained under `application/variants/`. The original person API is retained as `app-original.py`.
