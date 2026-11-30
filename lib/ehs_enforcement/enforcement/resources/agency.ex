defmodule EhsEnforcement.Enforcement.Agency do
  @moduledoc """
  Represents an enforcement agency (HSE, ONR, ORR, EA, etc.)
  """

  use Ash.Resource,
    fragments: [
      EhsEnforcement.Admin.PublishedPolicies,
      EhsEnforcement.Enforcement.Releases.PublishAction
    ],
    domain: EhsEnforcement.Enforcement,
    data_layer: AshPostgres.DataLayer,
    extensions: [AshArchival.Resource]

  postgres do
    table("agencies")
    repo(EhsEnforcement.Repo)
  end

  attributes do
    uuid_primary_key(:id)

    attribute :code, :atom do
      allow_nil?(false)
      # UK Safety Regulatory Agencies - see docs-dev/research/regulatory-agency-overview.md
      constraints(
        one_of: [
          # Implemented
          :hse,
          :ea,
          :sepa,
          # High priority
          :nrw,
          # Medium priority
          :orr,
          :mca,
          :caa,
          :cqc,
          :dwi,
          :opss,
          :gc,
          # Lower priority
          :onr,
          :fra,
          :niea,
          :fsa,
          :ico
        ]
      )
    end

    attribute(:name, :string, allow_nil?: false)
    attribute(:base_url, :string)
    attribute(:enabled, :boolean, default: true)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  relationships do
    has_many :cases, EhsEnforcement.Enforcement.Case
    has_many :notices, EhsEnforcement.Enforcement.Notice
  end

  identities do
    identity(:unique_code, [:code])
  end

  # Deletes are tombstones (admin-production-split.md §4.4): destroy sets
  # archived_at and reads hide the row. :read_archived sees archived rows;
  # :purge really deletes (test fixtures; unguarded until step 4's policies).
  archive do
    exclude_read_actions([:read_archived])
    exclude_destroy_actions([:purge])
  end

  validations do
    # A destroy refuses while live children reference the row, as the
    # NO ACTION foreign keys did before archival.
    validate(
      {EhsEnforcement.Enforcement.Validations.NoLiveChildren,
       children: [
         {EhsEnforcement.Enforcement.Case, :agency_id},
         {EhsEnforcement.Enforcement.Notice, :agency_id}
       ]},
      on: [:destroy]
    )
  end

  actions do
    defaults([:read, :destroy])

    read :read_archived do
      description "Reads archived rows too (excluded from the archive filter)"
    end

    update :unarchive do
      description "Restore an archived row"
      accept([])
      require_atomic?(false)
      change(set_attribute(:archived_at, nil))
    end

    destroy :purge do
      description "A real delete, for test fixtures"
    end

    create :create do
      primary?(true)
      accept([:code, :name, :base_url, :enabled])
    end

    update :update do
      primary?(true)
      accept([:name, :base_url, :enabled])
    end
  end

  aggregates do
    count(:total_cases, :cases)
    sum(:total_fines, :cases, :offence_fine)
    max(:last_sync, :cases, :last_synced_at)
  end

  code_interface do
    define(:create, args: [:code, :name])
    define(:update)
  end
end
