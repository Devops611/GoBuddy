BEGIN;
CREATE TABLE public.platform_schema (version integer PRIMARY KEY CHECK (version > 0), applied_at timestamptz NOT NULL DEFAULT now());
REVOKE ALL ON public.platform_schema FROM PUBLIC;
INSERT INTO public.platform_schema(version) VALUES (1);
COMMIT;
