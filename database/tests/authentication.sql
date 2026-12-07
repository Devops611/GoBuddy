-- Isolated local test database; migration administrator required for fixtures.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO public.users(id,email) VALUES ('00000000-0000-0000-0000-000000000031','auth-test@example.invalid');
-- Deliberately synthetic PHC string, NOT a usable password hash.
INSERT INTO identity_private.credentials(user_id,password_hash) VALUES
 ('00000000-0000-0000-0000-000000000031','$argon2id$synthetic-fixture-not-for-authentication');
INSERT INTO identity_private.sessions(user_id,token_digest,credential_version,created_at,expires_at,revoked_at) VALUES
 ('00000000-0000-0000-0000-000000000031',decode(repeat('01',32),'hex'),1,now()-interval '1 hour',now()+interval '1 hour',NULL),
 ('00000000-0000-0000-0000-000000000031',decode(repeat('02',32),'hex'),1,now()-interval '2 hours',now()-interval '1 hour',NULL),
 ('00000000-0000-0000-0000-000000000031',decode(repeat('03',32),'hex'),1,now()-interval '1 hour',now()+interval '1 hour',now()),
 ('00000000-0000-0000-0000-000000000031',decode(repeat('04',32),'hex'),2,now()-interval '1 hour',now()+interval '1 hour',NULL);
SET LOCAL ROLE dobuddy_auth;
DO $$ BEGIN
 IF (SELECT count(*) FROM identity_private.resolve_session(decode(repeat('01',32),'hex'))) <> 1 THEN RAISE EXCEPTION 'Active session rejected'; END IF;
 IF EXISTS (SELECT FROM identity_private.resolve_session(decode(repeat('02',32),'hex'))) THEN RAISE EXCEPTION 'Expired session accepted'; END IF;
 IF EXISTS (SELECT FROM identity_private.resolve_session(decode(repeat('03',32),'hex'))) THEN RAISE EXCEPTION 'Revoked session accepted'; END IF;
 IF EXISTS (SELECT FROM identity_private.resolve_session(decode(repeat('04',32),'hex'))) THEN RAISE EXCEPTION 'Stale session accepted'; END IF;
 IF EXISTS (SELECT FROM identity_private.resolve_session(decode(repeat('ff',32),'hex'))) THEN RAISE EXCEPTION 'Unknown session accepted'; END IF;
 IF has_table_privilege(current_user,'public.workspaces','SELECT') OR has_table_privilege(current_user,'identity_private.credentials','UPDATE') THEN RAISE EXCEPTION 'Excessive identity grants'; END IF;
END $$;
UPDATE identity_private.sessions SET revoked_at = now() WHERE token_digest = decode(repeat('01',32),'hex');
DO $$ BEGIN
 IF EXISTS (SELECT FROM identity_private.resolve_session(decode(repeat('01',32),'hex'))) THEN RAISE EXCEPTION 'Logout did not revoke session'; END IF;
END $$;
RESET ROLE;
UPDATE identity_private.credentials SET disabled_at = now(),credential_version = 2 WHERE user_id = '00000000-0000-0000-0000-000000000031';
SET LOCAL ROLE dobuddy_auth;
DO $$ BEGIN
 IF EXISTS (SELECT FROM identity_private.resolve_session(decode(repeat('04',32),'hex'))) THEN RAISE EXCEPTION 'Disabled account accepted'; END IF;
END $$;
RESET ROLE;
SET LOCAL ROLE dobuddy_app;
DO $$ DECLARE ns oid; tbl oid; BEGIN
 SELECT oid INTO ns FROM pg_catalog.pg_namespace WHERE nspname = 'identity_private';
 SELECT c.oid INTO tbl FROM pg_catalog.pg_class c WHERE c.relnamespace = ns AND c.relname = 'sessions';
 IF ns IS NULL OR tbl IS NULL THEN RAISE EXCEPTION 'Identity storage not found'; END IF;
 IF has_schema_privilege(current_user,ns,'USAGE') OR has_table_privilege(current_user,tbl,'SELECT') THEN RAISE EXCEPTION 'Tenant role can access identity storage'; END IF;
END $$;
ROLLBACK;
