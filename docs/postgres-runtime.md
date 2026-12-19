# PostgreSQL runtime

PostgreSQL is now the default npm start runtime. Set DATABASE_URL and use a fresh database. Use compose.postgres.yaml for local deployment; legacy SQLite remains available via npm run start:sqlite. Sessions expire after 30 days. HTTP integration tests use TEST_DATABASE_URL and a disposable database. Do not expose publicly until tests and security review pass. Flutter moderation UI, socket integration tests, restore verification and comprehensive concurrency hardening remain outstanding.
