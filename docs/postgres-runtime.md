# Experimental PostgreSQL runtime

Use `npm run start:postgres` with DATABASE_URL, or `docker compose -f compose.postgres.yaml up --build` with POSTGRES_PASSWORD and DATABASE_URL configured. This parallel runtime is experimental; legacy SQLite remains the default until end-to-end verification. Do not expose publicly. Existing API shapes are intended to remain compatible, but async error handling, transaction boundaries, session hardening and Flutter compatibility need further validation. No old accounts are migrated.
