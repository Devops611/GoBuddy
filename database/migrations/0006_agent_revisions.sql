BEGIN;
ALTER TABLE agent_versions ADD COLUMN name text CHECK(length(btrim(name)) BETWEEN 1 AND 120);
ALTER TABLE agents NO FORCE ROW LEVEL SECURITY;
ALTER TABLE agent_versions NO FORCE ROW LEVEL SECURITY;
UPDATE agent_versions v SET name=a.name FROM agents a WHERE (v.tenant_id,v.workspace_id,v.agent_id)=(a.tenant_id,a.workspace_id,a.id);
ALTER TABLE agents FORCE ROW LEVEL SECURITY;
ALTER TABLE agent_versions FORCE ROW LEVEL SECURITY;
ALTER TABLE agent_versions ALTER COLUMN name SET NOT NULL;
-- No update/delete privileges on historical revisions. Registry names remain immutable.
INSERT INTO platform_schema(version) VALUES(6);
COMMIT;
