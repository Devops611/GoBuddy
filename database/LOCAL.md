# Local identity and tenancy foundation

`./scripts/init-local.sh` creates `.env` with a random administrator password,
starts an isolated PostgreSQL 16 container on a named volume, applies migrations
1–6 through `./scripts/migrate-local.sh`, and provisions two restricted LOGIN
roles. It is safe to re-run; secrets are only generated when `.env` is missing.

## Migration runner

`scripts/migrate.sh` applies `database/migrations/NNNN_*.sql` in numeric order
inside one advisory-locked psql session. Each migration runs in a transaction
with its `public.migration_history` ledger row (filename + SHA-256 checksum), so
a failed migration rolls back and nothing is recorded. Re-running skips applied
versions; a changed already-applied file is refused. Volumes created before the
ledger existed are adopted from `platform_schema` after checksum recording.
Run only one migration operator at a time.

Migrations create cluster-wide roles (`dobuddy_app`, `dobuddy_auth`,
`dobuddy_onboarding`). Applying them to a second database in the *same*
PostgreSQL cluster fails at `0004_onboarding.sql` because `CREATE ROLE` is not
idempotent. Use one cluster per local environment (the compose file does this)
or a separate cluster for additional databases.

## Runtime roles

`./scripts/provision-local-roles.sh` creates:

| Login | Inherits | Can read | Cannot |
|---|---|---|---|
| `dobuddy_auth_login` | `dobuddy_auth` | `identity_private` credential/session tables, `public.users(id,email)` | tenant tables, schema `identity_private` beyond its grants |
| `dobuddy_app_login` | `dobuddy_app` | tenant tables through forced RLS | `identity_private`, `users`, writes outside granted statements |

Both logins are `NOSUPERUSER NOCREATEDB NOCREATEROLE NOBYPASSRLS NOREPLICATION`
and inherit only their own group role. The script refuses to continue if those
assertions fail and writes the resulting URLs to `.env`. The API repeats the
check at startup: it exits instead of serving if either pool connects as a role
with elevated attributes. Never reuse these local credentials elsewhere.

## First user

```sh
./scripts/create-local-user.sh owner@example.invalid
```

The password is read without echo (or from `LOCAL_USER_PASSWORD` for CI) and
hashed with Argon2id inside the API image; it is never passed in argv. Re-running
for the same email rotates the hash and increments `credential_version`, which
revokes existing sessions.

## Verification

```sh
./scripts/verify-local.sh
```

This applies and repeats migrations, rejects checksum drift, proves a failed
migration rolls back on a disposable fresh cluster, and runs every file in
`database/tests/` as the administrator with fixtures rolled back. The API uses
the two restricted logins above; the tests switch to `dobuddy_auth` and
`dobuddy_app` to prove grant separation and tenant isolation.
