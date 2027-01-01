# PostgreSQL database tier

The schema is taken from `multi_user_with_gender_location_v3.py` in the uploaded source folder. The API also creates this table during application startup; `init.sql` is provided for a separately managed PostgreSQL VM or database.

- Engine: PostgreSQL
- Port: TCP 5432
- Database name: configure via `POSTGRES_DB`
- Table: `persons`
- Unique key: `email`

Do not expose PostgreSQL publicly. Permit inbound TCP 5432 only from the Application subnet. Store credentials in Key Vault / managed identity based secret retrieval or a protected deployment secret, never in source control.

## Configure a separately installed PostgreSQL VM

On the DB VM, create the login and database interactively so the password is not saved in this repository:

```bash
sudo -u postgres psql
```

At the `psql` prompt:

```sql
CREATE ROLE personapp LOGIN;
\password personapp
CREATE DATABASE persondb OWNER personapp;
\q
```

Then apply the schema (the API also creates the table at startup):

```bash
psql "host=127.0.0.1 dbname=persondb user=personapp" -f init.sql
```

When prompted, enter the password you set. Ensure PostgreSQL listens on `172.16.3.10`, and that `pg_hba.conf` permits only `172.16.2.0/24` for this application role.
