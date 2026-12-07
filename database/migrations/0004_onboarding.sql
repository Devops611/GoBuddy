BEGIN;
-- Requires a trusted local migration administrator. The function owner is not a login.
CREATE ROLE dobuddy_onboarding NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOBYPASSRLS;
GRANT USAGE ON SCHEMA public, identity_private TO dobuddy_onboarding;
GRANT SELECT ON identity_private.sessions, identity_private.credentials TO dobuddy_onboarding;
GRANT EXECUTE ON FUNCTION identity_private.resolve_session(bytea) TO dobuddy_onboarding;
GRANT SELECT, INSERT ON public.organizations, public.memberships TO dobuddy_onboarding;
GRANT INSERT ON public.workspaces TO dobuddy_onboarding;
CREATE POLICY onboarding_members_read ON public.memberships FOR SELECT TO dobuddy_onboarding
 USING (user_id = NULLIF(current_setting('app.onboarding_user',true),'')::uuid);
CREATE POLICY onboarding_org_read ON public.organizations FOR SELECT TO dobuddy_onboarding
 USING (EXISTS (SELECT 1 FROM public.memberships m WHERE m.tenant_id = organizations.id));
CREATE POLICY onboarding_org_insert ON public.organizations FOR INSERT TO dobuddy_onboarding
 WITH CHECK (id = public.app_tenant_id());
CREATE POLICY onboarding_member_insert ON public.memberships FOR INSERT TO dobuddy_onboarding
 WITH CHECK (tenant_id = public.app_tenant_id() AND user_id = NULLIF(current_setting('app.onboarding_user',true),'')::uuid AND role = 'owner');
CREATE POLICY onboarding_workspace_insert ON public.workspaces FOR INSERT TO dobuddy_onboarding
 WITH CHECK (tenant_id = public.app_tenant_id());
CREATE FUNCTION identity_private.list_organizations(p_digest bytea)
RETURNS TABLE(id uuid, name text, role text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
DECLARE v_user uuid;
BEGIN
 SELECT s.user_id INTO v_user FROM identity_private.resolve_session(p_digest) s;
 IF v_user IS NULL THEN RAISE EXCEPTION 'Invalid session' USING ERRCODE='28000'; END IF;
 PERFORM set_config('app.onboarding_user',v_user::text,true);
 RETURN QUERY SELECT o.id,o.name,m.role FROM public.organizations o JOIN public.memberships m ON m.tenant_id=o.id WHERE m.user_id=v_user ORDER BY o.name,o.id;
END $$;
CREATE FUNCTION identity_private.create_organization(p_digest bytea,p_name text,p_workspace text)
RETURNS TABLE(organization_id uuid, workspace_id uuid)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
DECLARE v_user uuid; v_org uuid := gen_random_uuid(); v_workspace uuid := gen_random_uuid();
BEGIN
 SELECT s.user_id INTO v_user FROM identity_private.resolve_session(p_digest) s;
 IF v_user IS NULL THEN RAISE EXCEPTION 'Invalid session' USING ERRCODE='28000'; END IF;
 IF p_name IS NULL OR p_workspace IS NULL OR length(btrim(p_name)) NOT BETWEEN 1 AND 120 OR length(btrim(p_workspace)) NOT BETWEEN 1 AND 120 THEN
  RAISE EXCEPTION 'Invalid name' USING ERRCODE='22023';
 END IF;
 PERFORM set_config('app.onboarding_user',v_user::text,true);
 PERFORM set_config('app.tenant_id',v_org::text,true);
 INSERT INTO public.organizations(id,name) VALUES(v_org,btrim(p_name));
 INSERT INTO public.memberships(tenant_id,user_id,role) VALUES(v_org,v_user,'owner');
 INSERT INTO public.workspaces(tenant_id,id,name) VALUES(v_org,v_workspace,btrim(p_workspace));
 RETURN QUERY SELECT v_org,v_workspace;
END $$;
ALTER FUNCTION identity_private.list_organizations(bytea) OWNER TO dobuddy_onboarding;
ALTER FUNCTION identity_private.create_organization(bytea,text,text) OWNER TO dobuddy_onboarding;
REVOKE ALL ON FUNCTION identity_private.list_organizations(bytea), identity_private.create_organization(bytea,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION identity_private.list_organizations(bytea), identity_private.create_organization(bytea,text,text) TO dobuddy_auth;
INSERT INTO public.platform_schema(version) VALUES (4);
COMMIT;
