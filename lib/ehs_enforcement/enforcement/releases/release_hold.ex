defmodule EhsEnforcement.Enforcement.Releases.ReleaseHold do
  @moduledoc """
  A hold keeps a row out of drafts (`admin-production-split.md` §4.4).

  Rollback (step 6b) writes an `active` hold for each row it restores. Only an
  explicit admin action (`:clear`) clears it; a scrape or job writing the row
  does not. A cleared hold makes the row eligible for the next draft whatever
  its `updated_at`, until a published release carries it (`released_in_id`,
  set by Publish in 6b).
  """

  use Ash.Resource,
    fragments: [EhsEnforcement.Admin.Policies],
    domain: EhsEnforcement.Enforcement,
    data_layer: AshPostgres.DataLayer

  postgres do
    table("release_holds")
    repo(EhsEnforcement.Repo)

    custom_indexes do
      index([:source_table, :row_id])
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

    attribute :status, :atom do
      allow_nil?(false)
      default(:active)
      constraints(one_of: [:active, :cleared])
      public?(true)
    end

    attribute(:cleared_by_login, :string, public?: true)
    attribute(:cleared_at, :utc_datetime_usec, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :release, EhsEnforcement.Enforcement.Releases.Release do
      description("The release whose rollback created the hold")
      allow_nil?(false)
      attribute_writable?(true)
    end

    belongs_to :released_in, EhsEnforcement.Enforcement.Releases.Release do
      description("The published release that carried the row after the hold cleared")
      allow_nil?(true)
      attribute_writable?(true)
    end
  end

  policies do
    policy action(:clear) do
      authorize_if(EhsEnforcement.Admin.Checks.AdminActor)
    end
  end

  actions do
    defaults([:read])

    create :create do
      primary?(true)
      accept([:source_table, :row_id, :release_id])
    end

    update :clear do
      description("An admin clears the hold; the row goes into the next draft")
      accept([])
      require_atomic?(false)
      validate({EhsEnforcement.Enforcement.Releases.Validations.StatusWas, status: :active})
      change(set_attribute(:status, :cleared))
      change(set_attribute(:cleared_at, &DateTime.utc_now/0))
      change(EhsEnforcement.Enforcement.Releases.Changes.SetClearedBy)
    end

    update :mark_released do
      description("Publish records the release that carried a cleared hold's row")
      require_atomic?(false)
      accept([:released_in_id])
      validate({EhsEnforcement.Enforcement.Releases.Validations.StatusWas, status: :cleared})
    end

    read :active do
      filter(expr(status == :active))
    end

    read :cleared_unreleased do
      filter(expr(status == :cleared and is_nil(released_in_id)))
    end
  end
end
