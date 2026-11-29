defmodule EhsEnforcement.Admin.Policies do
  @moduledoc """
  Policies for the admin-only resources: only an admin or a system actor
  (`EhsEnforcement.Admin.Actor`) may call any action. Added with
  `fragments: [EhsEnforcement.Admin.Policies]`.
  """
  use Spark.Dsl.Fragment,
    of: Ash.Resource,
    authorizers: [Ash.Policy.Authorizer]

  policies do
    policy always() do
      authorize_if(EhsEnforcement.Admin.Checks.AdminActor)
      authorize_if(EhsEnforcement.Admin.Checks.SystemActor)
    end
  end
end
