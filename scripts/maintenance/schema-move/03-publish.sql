-- Steps 5 and 7 of the schema move (admin-production-split.md §4.3), after the
-- public migration pass: consent to app, and the tenant's grants.
--   psql -v db=<database> -f 03-publish.sql
\set ON_ERROR_STOP on

SELECT current_database() = :'db' AS right_db,
       to_regclass('public.cases') IS NOT NULL AS public_built \gset
\if :right_db
\else
  \echo 'WRONG DATABASE: connected to a database other than' :'db'
  \quit
\endif
\if :public_built
\else
  \echo 'public.cases is missing: run the public migration pass first'
  \quit
\endif

BEGIN;

-- step 5: the fresh public.consent_settings becomes the tenant-owned copy in
-- app; workbench keeps its own for admin /consent
ALTER TABLE public.consent_settings SET SCHEMA app;

-- tenant: SELECT on the shared (published) tables only; app read and write
GRANT USAGE ON SCHEMA public, app TO enforcement_tenant;
GRANT SELECT ON public.agencies, public.cases, public.legislation, public.metrics,
                public.notices, public.offences, public.offenders TO enforcement_tenant;
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA app TO enforcement_tenant;

COMMIT;

SELECT table_schema, count(*) AS tables FROM information_schema.tables
 WHERE table_schema IN ('workbench', 'public', 'app') GROUP BY 1 ORDER BY 1;
