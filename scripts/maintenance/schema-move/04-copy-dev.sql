-- DEV ONLY, interim until the first real release (step 6): copy the seven
-- shared tables workbench -> public so the dev frontend still shows data.
-- Never run in prod: there, public is filled only by the Publish job.
--   psql -v db=sertantai_enforcement_dev -f 04-copy-dev.sql
\set ON_ERROR_STOP on

SELECT current_database() = :'db' AND :'db' LIKE '%\_dev' AS right_db \gset
\if :right_db
\else
  \echo 'Refusing: this script runs only on a *_dev database named by -v db'
  \quit
\endif

BEGIN;

-- Parents first, for the foreign keys. Columns are listed from public's own
-- definition, so a different column order in workbench doesn't matter.
SELECT format('INSERT INTO public.%1$I (%2$s) SELECT %2$s FROM workbench.%1$I', t.name,
              (SELECT string_agg(quote_ident(column_name), ', ' ORDER BY ordinal_position)
                 FROM information_schema.columns
                WHERE table_schema = 'public' AND table_name = t.name))
  FROM unnest(ARRAY['agencies', 'offenders', 'legislation', 'cases', 'notices', 'offences',
                    'metrics']) WITH ORDINALITY AS t(name, ord)
 ORDER BY t.ord
\gexec

COMMIT;
