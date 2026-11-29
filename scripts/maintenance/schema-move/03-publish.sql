-- Steps 5 and 7 of the schema move (admin-production-split.md §4.3), after the
-- public migration pass: consent to app, the grants, Electric's publication.
--   psql -v db=<database> -v stream_id=default -f 03-publish.sql
-- The publication must be named electric_publication_<ELECTRIC_REPLICATION_STREAM_ID>.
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

-- Electric: SELECT on the shared tables; REPLICATION is on the role
GRANT USAGE ON SCHEMA public TO enforcement_electric;
GRANT SELECT ON public.agencies, public.cases, public.legislation, public.metrics,
                public.notices, public.offences, public.offenders TO enforcement_electric;

-- step 7: the publication Electric expects, on the published tables; Electric
-- runs with ELECTRIC_MANUAL_TABLE_PUBLISHING=true
SELECT format('DROP PUBLICATION IF EXISTS %I', 'electric_publication_' || :'stream_id') \gexec
SELECT format(
  'CREATE PUBLICATION %I FOR TABLE public.agencies, public.cases, public.legislation, '
  'public.metrics, public.notices, public.offences, public.offenders',
  'electric_publication_' || :'stream_id') \gexec
SELECT format('ALTER PUBLICATION %I OWNER TO enforcement_admin',
              'electric_publication_' || :'stream_id') \gexec

ALTER TABLE public.agencies    REPLICA IDENTITY FULL;
ALTER TABLE public.cases       REPLICA IDENTITY FULL;
ALTER TABLE public.legislation REPLICA IDENTITY FULL;
ALTER TABLE public.metrics     REPLICA IDENTITY FULL;
ALTER TABLE public.notices     REPLICA IDENTITY FULL;
ALTER TABLE public.offences    REPLICA IDENTITY FULL;
ALTER TABLE public.offenders   REPLICA IDENTITY FULL;

COMMIT;

SELECT pubname, schemaname || '.' || tablename AS published FROM pg_publication_tables ORDER BY 2;
SELECT table_schema, count(*) AS tables FROM information_schema.tables
 WHERE table_schema IN ('workbench', 'public', 'app') GROUP BY 1 ORDER BY 1;
