-- Step 1 of the schema move (admin-production-split.md §4.3): the three DB roles.
-- Roles are cluster-wide. Idempotent: an existing role keeps its password.
--   psql -v admin_pw=... -v tenant_pw=... -v electric_pw=... -f 01-roles.sql
\set ON_ERROR_STOP on

SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', r.name, r.pw)
  FROM (VALUES ('enforcement_admin', :'admin_pw'),
               ('enforcement_tenant', :'tenant_pw'),
               ('enforcement_electric', :'electric_pw')) AS r(name, pw)
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r.name)
\gexec

ALTER ROLE enforcement_electric REPLICATION;
ALTER ROLE enforcement_admin    SET search_path = workbench, extensions;
ALTER ROLE enforcement_tenant   SET search_path = public, app, extensions;
ALTER ROLE enforcement_electric SET search_path = public;

SELECT rolname, rolreplication, rolconfig FROM pg_roles
 WHERE rolname LIKE 'enforcement\_%' ORDER BY 1;
