-- Exact row count of every table in one schema.
--   psql -v schema=public -f rowcounts.sql
\set ON_ERROR_STOP on
SELECT table_name,
       (xpath('/row/c/text()',
              query_to_xml(format('SELECT count(*) AS c FROM %I.%I', table_schema, table_name),
                           false, true, '')))[1]::text::bigint AS row_count
  FROM information_schema.tables
 WHERE table_schema = :'schema' AND table_type = 'BASE TABLE'
 ORDER BY 1;
