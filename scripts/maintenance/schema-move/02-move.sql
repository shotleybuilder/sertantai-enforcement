-- Steps 1-3 of the schema move (admin-production-split.md §4.3): schemas,
-- extensions, and every table into workbench. One transaction.
-- Run as a superuser, with every app, Electric and psql session on the DB stopped:
--   psql -v db=<database> -f 02-move.sql
-- Next: the public migration pass as enforcement_admin (mix ehs.migrate, or
-- EhsEnforcement.Release.migrate in a release), then 03-publish.sql.
\set ON_ERROR_STOP on

SELECT current_database() = :'db' AS right_db,
       to_regclass('public.schema_migrations') IS NOT NULL AS unmoved,
       to_regnamespace('workbench') IS NULL AS no_workbench \gset
\if :right_db
\else
  \echo 'WRONG DATABASE: connected to a database other than' :'db'
  \quit
\endif
\if :unmoved
\else
  \echo 'public.schema_migrations is missing: already moved, or not this app'
  \quit
\endif
\if :no_workbench
\else
  \echo 'schema workbench already exists: aborting'
  \quit
\endif

BEGIN;

-- step 1: schemas
CREATE SCHEMA workbench AUTHORIZATION enforcement_admin;
CREATE SCHEMA extensions;
CREATE SCHEMA app AUTHORIZATION enforcement_admin;
ALTER SCHEMA public OWNER TO enforcement_admin;
GRANT USAGE ON SCHEMA extensions TO enforcement_admin, enforcement_tenant, enforcement_electric;

-- step 2: the four extensions
ALTER EXTENSION citext SET SCHEMA extensions;
ALTER EXTENSION pg_trgm SET SCHEMA extensions;
ALTER EXTENSION "uuid-ossp" SET SCHEMA extensions;
ALTER EXTENSION pg_stat_statements SET SCHEMA extensions;

-- The old publication lists the tables by OID, so it would follow them into
-- workbench. 03-publish.sql recreates it on the published tables.
DROP PUBLICATION IF EXISTS electric_publication_default;

-- step 3: every table (owned sequences, indexes and constraints move with it),
-- then Oban's enum type
DO $$
DECLARE t text;
BEGIN
  FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' LOOP
    EXECUTE format('ALTER TABLE public.%I SET SCHEMA workbench', t);
    EXECUTE format('ALTER TABLE workbench.%I OWNER TO enforcement_admin', t);
  END LOOP;
END $$;
ALTER TYPE public.oban_job_state SET SCHEMA workbench;
ALTER TYPE workbench.oban_job_state OWNER TO enforcement_admin;

-- The org-context functions stay in public (only the tenant's jwt_auth.ex calls
-- them, until step 7).
ALTER FUNCTION public.set_current_org_id(uuid) OWNER TO enforcement_admin;
ALTER FUNCTION public.get_current_org_id() OWNER TO enforcement_admin;
ALTER FUNCTION public.has_org_context() OWNER TO enforcement_admin;

COMMIT;

\echo 'Left in public (expect only the three functions):'
SELECT 'table' AS kind, tablename AS name FROM pg_tables WHERE schemaname = 'public'
UNION ALL SELECT 'view', viewname FROM pg_views WHERE schemaname = 'public'
UNION ALL SELECT 'sequence', sequence_name FROM information_schema.sequences WHERE sequence_schema = 'public'
UNION ALL SELECT 'type', typname FROM pg_type
           WHERE typnamespace = 'public'::regnamespace AND typtype IN ('e', 'd', 'c') AND typrelid = 0
UNION ALL SELECT 'function', proname FROM pg_proc WHERE pronamespace = 'public'::regnamespace
ORDER BY 1, 2;
