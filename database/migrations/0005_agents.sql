BEGIN;
CREATE TABLE agents (
 tenant_id uuid NOT NULL, workspace_id uuid NOT NULL, id uuid NOT NULL DEFAULT gen_random_uuid(),
 name text NOT NULL CHECK(length(btrim(name)) BETWEEN 1 AND 120),
 enabled boolean NOT NULL DEFAULT false,
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,workspace_id,id),
 FOREIGN KEY(tenant_id,workspace_id) REFERENCES workspaces(tenant_id,id)
);
CREATE TABLE agent_versions (
 tenant_id uuid NOT NULL, workspace_id uuid NOT NULL, agent_id uuid NOT NULL,
 version integer NOT NULL CHECK(version > 0),
 specialization text NOT NULL CHECK(length(btrim(specialization)) BETWEEN 1 AND 120),
 instructions text NOT NULL CHECK(length(btrim(instructions)) BETWEEN 1 AND 4000),
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(tenant_id,workspace_id,agent_id,version),
 FOREIGN KEY(tenant_id,workspace_id,agent_id) REFERENCES agents(tenant_id,workspace_id,id)
);
ALTER TABLE agents ENABLE ROW LEVEL SECURITY;
ALTER TABLE agents FORCE ROW LEVEL SECURITY;
ALTER TABLE agent_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE agent_versions FORCE ROW LEVEL SECURITY;
CREATE POLICY agent_scope ON agents TO dobuddy_app USING (tenant_id=app_tenant_id()) WITH CHECK (tenant_id=app_tenant_id());
CREATE POLICY version_scope ON agent_versions TO dobuddy_app USING (tenant_id=app_tenant_id()) WITH CHECK (tenant_id=app_tenant_id());
REVOKE ALL ON agents,agent_versions FROM PUBLIC;
GRANT SELECT,INSERT ON agents,agent_versions TO dobuddy_app;
INSERT INTO platform_schema(version) VALUES(5);
COMMIT;
