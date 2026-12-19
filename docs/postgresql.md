# PostgreSQL transition

The async pool and transaction layer are available in `server/postgres.js`. Run `npm run db:init` with DATABASE_URL set to a new PostgreSQL database. The HTTP and Socket.IO runtime still uses SQLite; do not switch production traffic yet. CI runs a PostgreSQL schema/transaction test using an isolated service. Backup: `sh scripts/backup-postgres.sh /secure/path/new.dump` with DATABASE_URL set. Keep backups private and test restore in an isolated database. No account migration is required for the planned clean installation. Docker still runs the legacy server.
