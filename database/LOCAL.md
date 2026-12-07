# Local identity and tenancy foundation

Run `./scripts/migrate-local.sh` from an isolated local checkout with Docker Compose and configured `.env`. It stops the API and applies missing migration versions in order. Run only one migration operator at a time. Existing version 1 volumes are retained.

Run `docker compose exec -T db sh -c 'psql -X -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < database/tests/tenant_isolation.sql` against an isolated local database. Fixtures roll back.

Before starting the API, use the local PostgreSQL administrator to create a dedicated LOGIN role with no superuser, owner, create-role, create-db or bypass-RLS privileges. Grant membership in `dobuddy_app` and use an inheriting login; use psql `\\password` interactively to assign its password. Set DATABASE_URL to that login, not POSTGRES_USER. The current health-only API does not expose tenant data. Future authenticated handlers must validate membership before setting transaction-local tenant context. The context variable itself is not authentication. Do not expose the database or arbitrary SQL to clients.

Pending: authentication, membership bootstrap, resource authorization, migration concurrency locking/checksums, live SQL tests and Rust compilation.
