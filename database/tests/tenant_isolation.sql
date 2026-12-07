-- Run as local migration administrator against an isolated database.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO organizations(id,name) VALUES ('00000000-0000-0000-0000-000000000001','Tenant A'),('00000000-0000-0000-0000-000000000002','Tenant B');
INSERT INTO workspaces(tenant_id,name) VALUES ('00000000-0000-0000-0000-000000000001','Workspace A'),('00000000-0000-0000-0000-000000000002','Workspace B');
SET LOCAL ROLE dobuddy_app;
DO $$ BEGIN
 IF EXISTS (SELECT FROM workspaces) THEN RAISE EXCEPTION 'Missing context exposed data'; END IF;
END $$;
SELECT set_config('app.tenant_id','00000000-0000-0000-0000-000000000001',true);
DO $$ BEGIN
 IF (SELECT count(*) FROM workspaces) <> 1 OR EXISTS (SELECT FROM workspaces WHERE name = 'Workspace B') THEN RAISE EXCEPTION 'Tenant isolation failed'; END IF;
 IF (SELECT count(*) FROM organizations) <> 1 THEN RAISE EXCEPTION 'Organization isolation failed'; END IF;
 IF has_table_privilege(current_user,'users','SELECT') OR has_table_privilege(current_user,'workspaces','INSERT') THEN RAISE EXCEPTION 'Excessive grants'; END IF;
END $$;
SELECT set_config('app.tenant_id','00000000-0000-0000-0000-000000000002',true);
DO $$ BEGIN
 IF (SELECT count(*) FROM workspaces) <> 1 OR EXISTS (SELECT FROM workspaces WHERE name = 'Workspace A') THEN RAISE EXCEPTION 'Reverse isolation failed'; END IF;
END $$;
ROLLBACK;
