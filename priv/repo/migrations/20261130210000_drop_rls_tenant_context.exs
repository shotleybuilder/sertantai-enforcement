defmodule EhsEnforcement.Repo.Migrations.DropRlsTenantContext do
  @moduledoc """
  Drops the RLS tenant-context functions from `20251120085618_add_rls_tenant_context`
  (admin-production-split.md, step 7; #15).

  No RLS policy ever used them, and `JwtAuth` called `set_current_org_id/1` on a
  pooled connection outside any transaction, so it had no effect. Published data
  is the same for every signed-in user; the tenant actor carries the org instead.

  In dev the functions exist only in `public`. The migration runs in both passes
  (`workbench`, then `public`); `IF EXISTS` makes the pass without them a no-op.
  `down` re-creates them in the pass's schema.
  """

  use Ecto.Migration

  def up do
    execute "DROP FUNCTION IF EXISTS has_org_context();"
    execute "DROP FUNCTION IF EXISTS get_current_org_id();"
    execute "DROP FUNCTION IF EXISTS set_current_org_id(uuid);"
  end

  def down do
    execute """
    CREATE OR REPLACE FUNCTION set_current_org_id(org_id uuid)
    RETURNS void AS $$
    BEGIN
      PERFORM set_config('app.current_org_id', org_id::text, false);
    END;
    $$ LANGUAGE plpgsql;
    """

    execute """
    CREATE OR REPLACE FUNCTION get_current_org_id()
    RETURNS uuid AS $$
    BEGIN
      RETURN current_setting('app.current_org_id', true)::uuid;
    END;
    $$ LANGUAGE plpgsql;
    """

    execute """
    CREATE OR REPLACE FUNCTION has_org_context()
    RETURNS boolean AS $$
    BEGIN
      RETURN current_setting('app.current_org_id', true) IS NOT NULL;
    END;
    $$ LANGUAGE plpgsql;
    """
  end
end
