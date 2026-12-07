\set ON_ERROR_STOP on
BEGIN;
INSERT INTO public.users(id,email) VALUES ('00000000-0000-0000-0000-000000000051','onboarding-a@example.invalid'),('00000000-0000-0000-0000-000000000052','onboarding-b@example.invalid');
INSERT INTO identity_private.credentials(user_id,password_hash) SELECT id,'$argon2id$synthetic-fixture-not-for-authentication' FROM public.users WHERE email IN ('onboarding-a@example.invalid','onboarding-b@example.invalid');
INSERT INTO identity_private.sessions(user_id,token_digest,credential_version,expires_at) VALUES ('00000000-0000-0000-0000-000000000051',decode(repeat('51',32),'hex'),1,now()+interval '1 hour'),('00000000-0000-0000-0000-000000000052',decode(repeat('52',32),'hex'),1,now()+interval '1 hour');
SET LOCAL ROLE dobuddy_auth;
DO $$ DECLARE a uuid; w uuid; BEGIN
 SELECT organization_id,workspace_id INTO a,w FROM identity_private.create_organization(decode(repeat('51',32),'hex'),'Test A','First');
 IF a IS NULL OR w IS NULL THEN RAISE EXCEPTION 'Creation returned no IDs'; END IF;
 IF NOT EXISTS (SELECT 1 FROM identity_private.list_organizations(decode(repeat('51',32),'hex')) o WHERE o.id=a AND o.role='owner') THEN RAISE EXCEPTION 'Owner missing'; END IF;
 IF EXISTS (SELECT 1 FROM identity_private.list_organizations(decode(repeat('52',32),'hex')) o WHERE o.id=a) THEN RAISE EXCEPTION 'Cross-tenant organization leak'; END IF;
 BEGIN PERFORM identity_private.create_organization(decode(repeat('ff',32),'hex'),'Denied','Denied'); RAISE EXCEPTION 'Unknown token accepted'; EXCEPTION WHEN invalid_authorization_specification THEN NULL; END;
 BEGIN PERFORM identity_private.create_organization(decode(repeat('51',32),'hex'),' ','First'); RAISE EXCEPTION 'Blank name accepted'; EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 IF has_table_privilege(current_user,'public.organizations','INSERT') THEN RAISE EXCEPTION 'Direct organization creation allowed'; END IF;
END $$;
RESET ROLE;
UPDATE identity_private.sessions SET revoked_at=now() WHERE token_digest=decode(repeat('51',32),'hex');
SET LOCAL ROLE dobuddy_auth;
DO $$ BEGIN
 BEGIN PERFORM identity_private.list_organizations(decode(repeat('51',32),'hex')); RAISE EXCEPTION 'Revoked session accepted'; EXCEPTION WHEN invalid_authorization_specification THEN NULL; END;
END $$;
RESET ROLE;
SET LOCAL ROLE dobuddy_app;
DO $$ BEGIN IF has_function_privilege(current_user,(SELECT p.oid FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='identity_private' AND p.proname='create_organization'),'EXECUTE') THEN RAISE EXCEPTION 'Tenant role can provision'; END IF; END $$;
ROLLBACK;
