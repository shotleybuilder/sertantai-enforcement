defmodule EhsEnforcement.Enforcement.Releases.ReleaseItem do
  @moduledoc """
  One row of a release: a frozen copy of a `workbench` row, taken at the
  draft, with its sha256 (`admin-production-split.md` §4.4).

  An item's frozen row is written once: the only update, `:set_before_image`,
  is Publish storing the published row it replaces (step 6b).
  """

  use Ash.Resource,
    fragments: [EhsEnforcement.Admin.Policies],
    domain: EhsEnforcement.Enforcement,
    data_layer: AshPostgres.DataLayer

  @tables ~w(agencies offenders legislation cases notices offences)

  @doc "The tables a release carries."
  def tables, do: @tables

  postgres do
    table("release_items")
    repo(EhsEnforcement.Repo)

    references do
      reference(:release, on_delete: :delete)
    end
  end

  attributes do
    uuid_primary_key(:id)

    attribute :source_table, :string do
      allow_nil?(false)
      constraints(match: ~r/\A(agencies|offenders|legislation|cases|notices|offences)\z/)
      public?(true)
    end

    attribute(:row_id, :uuid, allow_nil?: false, public?: true)

    attribute :op, :atom do
      allow_nil?(false)
      constraints(one_of: [:upsert, :delete])
      public?(true)
    end

    attribute :row, :map do
      allow_nil?(false)
      description("The frozen copy of the row, as JSON")
      public?(true)
    end

    attribute(:sha256, :string, allow_nil?: false, public?: true)
    attribute(:before_image, :map, public?: true)

    create_timestamp(:inserted_at)
  end

  relationships do
    belongs_to :release, EhsEnforcement.Enforcement.Releases.Release do
      allow_nil?(false)
      attribute_writable?(true)
    end
  end

  identities do
    identity(:unique_row_per_release, [:release_id, :source_table, :row_id])
  end

  actions do
    defaults([:read])

    create :create do
      primary?(true)
      accept([:release_id, :source_table, :row_id, :op, :row, :sha256])
    end

    update :set_before_image do
      description("Publish stores the published row's before-image (nil: the row is new)")
      require_atomic?(false)
      accept([:before_image])
    end

    read :for_release do
      argument(:release_id, :uuid, allow_nil?: false)
      filter(expr(release_id == ^arg(:release_id)))
    end
  end
end
