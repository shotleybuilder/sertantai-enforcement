defmodule EhsEnforcement.ReleaseFixtures do
  @moduledoc """
  Fixtures for the release tests (session 2026-11-30-admin-split-releases-draft).

  `publish_copy!/1` writes a copy of a workbench record into `public` (same id),
  standing in for Publish (step 6b) so the checks have a published copy to
  compare with. Tests only.
  """
  import EhsEnforcement.TestActor

  require Ash.Query

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.{Frozen, Published, Release, ReleaseHold}

  def admin, do: Actor.admin("tester")

  @doc "An in-memory item, as the checks see one."
  def item(table, record, op \\ :upsert),
    do: item_row(table, Frozen.freeze(record), op)

  def item_row(table, %{"id" => id} = row, op \\ :upsert),
    do: %{source_table: table, row_id: id, op: op, row: row, sha256: Frozen.hash(row)}

  @doc "Copies a workbench offender into public with the same id and the given overrides."
  def publish_offender!(offender, overrides \\ %{}) do
    Published.with_published(fn ->
      Enforcement.Offender
      |> Ash.Changeset.for_create(
        :create,
        Map.merge(%{name: offender.name, address: offender.address}, overrides),
        actor: test_actor()
      )
      |> Ash.Changeset.force_change_attribute(:id, offender.id)
      |> Ash.create!(return_notifications?: true)
      |> elem(0)
    end)
  end

  @doc "Checks a drafted release (it must pass every check) and publishes it into public."
  def publish!(release) do
    {:ok, %{status: :approved} = approved} = Releases.run_checks(release, test_actor())
    {:ok, published} = Releases.publish(approved, test_actor())
    published
  end

  @doc "n more cases for an agency and offender, so one delete is a small share of the table."
  def cases!(agency, offender, n) do
    for i <- 1..n, do: EhsEnforcement.ArchivalFixtures.case_for(agency, offender, "BULK-#{i}")
  end

  @doc "Published rows of a resource, read from public."
  def published(resource, id) do
    Published.with_published(fn ->
      resource
      |> Ash.Query.for_read(:read, %{}, actor: test_actor())
      |> Ash.Query.filter(id == ^id)
      |> Ash.read_one!()
    end)
  end

  def published_count(resource), do: Published.count(resource, test_actor())

  def draft! do
    {:ok, release} = Releases.draft(test_actor())
    release
  end

  def items!(release) do
    {:ok, items} = Releases.items(release, test_actor())
    items
  end

  def item_for(release, table, row_id),
    do: Enum.find(items!(release), &(&1.source_table == table and &1.row_id == row_id))

  def hold!(release, table, row_id) do
    ReleaseHold
    |> Ash.Changeset.for_create(
      :create,
      %{source_table: table, row_id: row_id, release_id: release.id},
      actor: test_actor()
    )
    |> Ash.create!()
  end

  def reload!(%Release{id: id}), do: Ash.get!(Release, id, actor: test_actor())
end
