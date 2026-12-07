BEGIN;
-- Separate identity connection from tenant-data connection. Provision its LOGIN
-- separately, without membership in dobuddy_app. No password is embedded here.
DO $$ BEGIN
 IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'dobuddy_auth') THEN
  CREATE ROLE dobuddy_auth NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOBYPASSRLS;
 END IF;
 IF EXISTS (SELECT FROM pg_roles WHERE rolname = 'dobuddy_auth' AND
  (rolsuper OR rolcreatedb OR rolcreaterole OR rolbypassrls OR rolcanlogin OR rolreplication)) THEN
  RAISE EXCEPTION 'Unsafe dobuddy_auth role';
 END IF;
 IF pg_has_role('dobuddy_auth','dobuddy_app','MEMBER') OR
    pg_has_role('dobuddy_app','dobuddy_auth','MEMBER') THEN
  RAISE EXCEPTION 'Identity and tenant roles must be separate';
 END IF;
END $$;
CREATE SCHEMA identity_private;
REVOKE ALL ON SCHEMA identity_private FROM PUBLIC;
GRANT USAGE ON SCHEMA identity_private TO dobuddy_auth;
CREATE TABLE identity_private.credentials (
 user_id uuid PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
 password_hash text NOT NULL CHECK (password_hash LIKE '$argon2id$%' AND length(password_hash) BETWEEN 40 AND 1024),
 credential_version bigint NOT NULL DEFAULT 1 CHECK (credential_version > 0),
 disabled_at timestamptz,
 updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE identity_private.sessions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 user_id uuid NOT NULL REFERENCES identity_private.credentials(user_id) ON DELETE CASCADE,
 token_digest bytea NOT NULL UNIQUE CHECK (octet_length(token_digest) = 32),
 credential_version bigint NOT NULL CHECK (credential_version > 0),
 created_at timestamptz NOT NULL DEFAULT now(),
 expires_at timestamptz NOT NULL,
 revoked_at timestamptz,
 CHECK (expires_at > created_at AND expires_at <= created_at + interval '24 hours'),
 CHECK (revoked_at IS NULL OR revoked_at >= created_at)
);
CREATE INDEX sessions_user_idx ON identity_private.sessions(user_id);
CREATE INDEX sessions_expiry_idx ON identity_private.sessions(expires_at);
REVOKE ALL ON ALL TABLES IN SCHEMA identity_private FROM PUBLIC, dobuddy_app;
GRANT SELECT (id,email) ON public.users TO dobuddy_auth;
GRANT SELECT ON identity_private.credentials TO dobuddy_auth;
GRANT SELECT, INSERT ON identity_private.sessions TO dobuddy_auth;
GRANT UPDATE (revoked_at) ON identity_private.sessions TO dobuddy_auth;
-- Lookup cannot return expired, revoked, disabled or outdated sessions.
-- SECURITY INVOKER: the dedicated identity role must already have read access.
CREATE FUNCTION identity_private.resolve_session(digest bytea)
RETURNS TABLE(user_id uuid, session_id uuid, expires_at timestamptz)
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = pg_catalog, identity_private AS $$
 SELECT s.user_id,s.id,s.expires_at
 FROM identity_private.sessions s
 JOIN identity_private.credentials c ON c.user_id = s.user_id
 WHERE s.token_digest = digest AND s.revoked_at IS NULL
 AND s.expires_at > statement_timestamp() AND c.disabled_at IS NULL
 AND s.credential_version = c.credential_version
$$;
REVOKE ALL ON FUNCTION identity_private.resolve_session(bytea) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION identity_private.resolve_session(bytea) TO dobuddy_auth;
INSERT INTO public.platform_schema(version) VALUES (3);
COMMIT;
