defmodule EhsEnforcement.Admin.PublishedPolicies do
  @moduledoc """
  Policies for the published resources (cases, notices, offenders, offences,
  legislation, agencies, metrics): an admin or system actor may call any
  action, and in the tenant image a signed-in tenant (`Tenant.Actor`) may
  read (step 7; no anonymous read). Added with
  `fragments: [EhsEnforcement.Admin.PublishedPolicies]`.
  """
  use Spark.Dsl.Fragment,
    of: Ash.Resource,
    authorizers: [Ash.Policy.Authorizer]

  policies do
    policy always() do
      authorize_if(EhsEnforcement.Admin.Checks.AdminActor)
      authorize_if(EhsEnforcement.Admin.Checks.SystemActor)
      authorize_if(EhsEnforcement.Admin.Checks.TenantRead)
    end
  end
end
