defmodule EhsEnforcement.SchemaPrefixTest do
  @moduledoc """
  AshPostgres builds some subqueries itself (the lateral joins of relationship
  loads with a limit, and of aggregates) and names their schema explicitly, from
  the repo's `default_prefix/0`, instead of leaving it to `search_path`. In the
  admin image that must be `workbench`, or those loads silently read the
  published copy (docs-dev/architecture/admin-production-split.md §4.3).
  Admin image only.
  """
  use EhsEnforcement.DataCase, async: true

  require Ash.Query

  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.{Case, Offender}

  test "the admin repo's default prefix is workbench" do
    assert EhsEnforcement.Repo.config()[:default_prefix] == "workbench"
  end

  test "a relationship load through a lateral join reads workbench" do
    {:ok, agency} =
      Enforcement.create_agency(%{code: :hse, name: "Health and Safety Executive"},
        actor: test_actor()
      )

    offenders =
      for n <- 1..2 do
        {:ok, offender} =
          Enforcement.create_offender(%{name: "Lateral Join Test #{n} Ltd"}, actor: test_actor())

        {:ok, _case} =
          Enforcement.create_case(
            %{
              agency_id: agency.id,
              offender_id: offender.id,
              regulator_id: "LATERAL-#{n}"
            },
            actor: test_actor()
          )

        offender
      end

    # A limit on a has_many loaded for several parents makes Ash use a lateral join.
    loaded =
      Offender
      |> Ash.Query.filter(id in ^Enum.map(offenders, & &1.id))
      |> Ash.Query.load(cases: Ash.Query.limit(Case, 1))
      |> Ash.read!(actor: test_actor())

    assert length(loaded) == 2
    assert Enum.all?(loaded, &(length(&1.cases) == 1))
  end
end
