defmodule EhsEnforcement.Enforcement.Releases.Release do
  @moduledoc """
  A release: a frozen batch of `workbench` rows on its way to `public`, the
  published copy (`admin-production-split.md` §4.4).

  Lifecycle: `draft → checking → checks_failed | awaiting_approval | approved
  → publishing → published | failed`, plus `rejected` and `rolled_back`.
  Step 6a builds the draft, the checks and approval; Publish and rollback
  (6b) use the later states.

  Use `EhsEnforcement.Enforcement.Releases` rather than these actions directly:
  it drafts the items, runs the checks and records their outcome.
  """

  use Ash.Resource,
    fragments: [EhsEnforcement.Admin.Policies],
    domain: EhsEnforcement.Enforcement,
    data_layer: AshPostgres.DataLayer

  alias EhsEnforcement.Enforcement.Releases.Changes
  alias EhsEnforcement.Enforcement.Releases.Validations.StatusWas

  @statuses [
    :draft,
    :checking,
    :checks_failed,
    :awaiting_approval,
    :approved,
    :rejected,
    :publishing,
    :published,
    :failed,
    :rolled_back
  ]

  @open_statuses [:draft, :checking, :awaiting_approval, :approved, :publishing]

  @doc "Every status a release can have."
  def statuses, do: @statuses

  @doc "The statuses of a release still in progress: only one may exist at a time."
  def open_statuses, do: @open_statuses

  postgres do
    table("releases")
    repo(EhsEnforcement.Repo)

    custom_indexes do
      index([:status])
    end

    # One open release at a time, as a database guarantee: the draft's own
    # check is a read, then an insert.
    custom_statements do
      statement :one_open_release do
        up(
          "CREATE UNIQUE INDEX releases_one_open ON releases ((true)) WHERE status IN ('draft', 'checking', 'awaiting_approval', 'approved', 'publishing')"
        )

        down("DROP INDEX releases_one_open")
      end
    end
  end

  attributes do
    uuid_primary_key(:id)

    attribute :status, :atom do
      allow_nil?(false)
      default(:draft)
      constraints(one_of: @statuses)
      public?(true)
    end

    attribute :watermark, :utc_datetime_usec do
      description("The newest updated_at among the release's items")
      public?(true)
    end

    attribute :items_hash, :string do
      description("sha256 over the items' hashes in (source_table, row_id) order")
      public?(true)
    end

    attribute :counts, :map do
      allow_nil?(false)
      default(%{})
      public?(true)
    end

    attribute :check_results, :map do
      allow_nil?(false)
      default(%{})
      public?(true)
    end

    attribute(:check_set_version, :integer, public?: true)

    attribute :sample_seed, :integer do
      description("Seed for the 50-row sample per table shown to a person")
      public?(true)
    end

    attribute(:drafted_by_login, :string, public?: true)
    attribute(:approved_by_login, :string, public?: true, description: ~s("auto" or a login))
    attribute(:approved_at, :utc_datetime_usec, public?: true)
    attribute(:rejected_by_login, :string, public?: true)
    attribute(:rejected_at, :utc_datetime_usec, public?: true)
    attribute(:published_at, :utc_datetime_usec, public?: true)
    attribute(:error, :string, public?: true, description: "Why Publish failed")
    attribute(:rolled_back_at, :utc_datetime_usec, public?: true)
    attribute(:rolled_back_by_login, :string, public?: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    has_many :items, EhsEnforcement.Enforcement.Releases.ReleaseItem do
      destination_attribute(:release_id)
    end
  end

  policies do
    # On top of the fragment's admin-or-system rule: a person decides.
    policy action([:approve, :reject, :mark_rolled_back]) do
      authorize_if(EhsEnforcement.Admin.Checks.AdminActor)
    end
  end

  actions do
    defaults([:read])

    read :open do
      filter(expr(status in ^@open_statuses))
    end

    read :latest_published do
      filter(expr(status == :published))
      prepare(build(sort: [published_at: :desc], limit: 1))
    end

    create :open_draft do
      accept([:drafted_by_login, :sample_seed])
    end

    update :freeze do
      require_atomic?(false)
      accept([:watermark, :items_hash, :counts])
      validate({StatusWas, status: :draft})
    end

    update :start_checks do
      require_atomic?(false)
      accept([])
      validate({StatusWas, status: :draft})
      change(set_attribute(:status, :checking))
    end

    update :record_checks do
      require_atomic?(false)
      accept([:status, :check_results, :check_set_version, :approved_by_login, :approved_at])
      validate({StatusWas, status: :checking})
      validate(attribute_in(:status, [:checks_failed, :awaiting_approval, :approved]))
    end

    update :approve do
      description("A person approves a release held by a warning")
      accept([])
      require_atomic?(false)
      validate({StatusWas, status: :awaiting_approval})
      change(Changes.VerifyItemsHash)
      change({Changes.Decide, status: :approved})
    end

    update :reject do
      accept([])
      require_atomic?(false)
      validate({StatusWas, status: :awaiting_approval})
      change({Changes.Decide, status: :rejected})
    end

    update :start_publishing do
      require_atomic?(false)
      accept([])
      validate({StatusWas, status: :approved})
      change(set_attribute(:status, :publishing))
    end

    update :mark_published do
      require_atomic?(false)
      accept([])
      validate({StatusWas, status: :publishing})
      change(set_attribute(:status, :published))
      change(set_attribute(:published_at, &DateTime.utc_now/0))
    end

    update :mark_failed do
      require_atomic?(false)
      accept([:error])
      validate({StatusWas, status: :publishing})
      change(set_attribute(:status, :failed))
    end

    update :mark_rolled_back do
      description("A person rolls back the newest published release (Releases.rollback/2)")
      require_atomic?(false)
      accept([])
      validate({StatusWas, status: :published})
      change(set_attribute(:status, :rolled_back))
      change(set_attribute(:rolled_back_at, &DateTime.utc_now/0))
      change(Changes.SetRolledBackBy)
    end
  end
end
