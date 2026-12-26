defmodule EhsEnforcement.Enforcement.Notice do
  @moduledoc """
  Represents an enforcement notice issued to an offender.
  """

  use Ash.Resource,
    fragments: [
      EhsEnforcement.Admin.PublishedPolicies,
      EhsEnforcement.Enforcement.Releases.PublishAction
    ],
    domain: EhsEnforcement.Enforcement,
    data_layer: AshPostgres.DataLayer,
    extensions: [AshOban, AshArchival.Resource],
    notifiers: [Ash.Notifier.PubSub]

  postgres do
    table("notices")
    repo(EhsEnforcement.Repo)

    identity_wheres_to_sql(
      unique_regulator_per_agency: "regulator_id IS NOT NULL AND regulator_id != ''"
    )

    # Maps the database's check constraints (migration 20251024091249) to field
    # errors: check_constraint(attribute, constraint_name). No `check:`, so
    # codegen leaves them to that migration.
    check_constraints do
      # compliance_date IS NULL OR notice_date IS NULL OR compliance_date >= notice_date
      check_constraint(:compliance_date, "dates_logical_order",
        message: "Compliance date must be on or after notice date"
      )

      # operative_date IS NULL OR notice_date IS NULL OR operative_date >= notice_date
      check_constraint(:operative_date, "operative_date_after_notice",
        message: "Operative date must be on or after notice date"
      )
    end

    custom_indexes do
      # Performance indexes for dashboard metrics calculations
      index([:offence_action_date], name: "notices_offence_action_date_index")
      index([:agency_id], name: "notices_agency_id_index")
      # The offender totals aggregates (Offender)
      index([:offender_id], name: "notices_offender_id_index")

      # Composite index for common query patterns (agency + date filtering)
      index([:agency_id, :offence_action_date], name: "notices_agency_date_index")

      # Text search indexes for regulator_id
      index([:regulator_id], name: "notices_regulator_id_index")

      # Action type filtering index
      index([:offence_action_type], name: "notices_offence_action_type_index")

      # pg_trgm GIN indexes for fuzzy text search
      index([:regulator_id], name: "notices_regulator_id_gin_trgm", using: "GIN")
      index([:notice_body], name: "notices_notice_body_gin_trgm", using: "GIN")
    end
  end

  pub_sub do
    # Use our PubSub module, not the Endpoint (match Cases pattern exactly)
    module(EhsEnforcement.PubSub)
    prefix("notice")

    # Broadcast when a notice is created
    # Topics: "notice:created" and "notice:created:<id>"
    publish(:create, ["created", :id])
    publish(:create, ["created"])

    # Broadcast when a notice is updated
    # Topics: "notice:updated" and "notice:updated:<id>"
    publish(:update, ["updated", :id])
    publish(:update, ["updated"])
    publish(:destroy, ["deleted", :id])
  end

  attributes do
    uuid_primary_key(:id)

    attribute(:regulator_id, :string)
    attribute(:regulator_ref_number, :string)
    attribute(:notice_date, :date)
    attribute(:operative_date, :date)
    attribute(:compliance_date, :date)
    attribute(:notice_body, :string)
    attribute(:offence_action_type, :string)
    attribute(:offence_action_date, :date)
    attribute(:url, :string)

    attribute(:offence_breaches, :string,
      description: "Description of regulation breaches/violations"
    )

    attribute(:penalty_amount, :decimal, description: "SEPA monetary penalty amount (FMP/VMP)")

    # FRA-specific fields (Fire & Rescue Authorities)
    attribute :notice_status, :atom do
      description "Current status of the notice (FRA: IN FORCE, COMPLIED, WITHDRAWN)"
      constraints(one_of: [:in_force, :complied, :withdrawn, :appealed, :cancelled])
    end

    attribute :premises_type, :string do
      description "Type of premises (FRA: SHOP, FACTORY WAREHOUSE, LICENSED PREMISES, etc.)"
    end

    attribute(:last_synced_at, :utc_datetime)

    # EA-specific fields for environmental enforcement notices
    attribute(:regulator_event_reference, :string)
    attribute(:environmental_impact, :string)
    attribute(:environmental_receptor, :string)
    attribute(:legal_act, :string)
    attribute(:legal_section, :string)
    attribute(:regulator_function, :string)

    create_timestamp(:inserted_at)
    update_timestamp(:updated_at)
  end

  calculations do
    calculate :computed_breaches_summary,
              :string,
              expr(
                fragment(
                  "COALESCE(
        (SELECT string_agg(
          CONCAT(l.legislation_title,
                 CASE WHEN o.legislation_part IS NOT NULL
                      THEN CONCAT(' / ', o.legislation_part)
                      ELSE '' END),
          '; ' ORDER BY o.sequence_number
        )
        FROM offences o
        JOIN legislation l ON l.id = o.legislation_id
        WHERE o.notice_id = ? AND o.archived_at IS NULL),
        '')",
                  id
                )
              ) do
      description "Computed summary of all offences/breaches linked to this notice"
    end
  end

  relationships do
    belongs_to :agency, EhsEnforcement.Enforcement.Agency do
      allow_nil?(false)
    end

    belongs_to :offender, EhsEnforcement.Enforcement.Offender do
      allow_nil?(false)
    end

    # Unified relationship (new schema)
    has_many :offences, EhsEnforcement.Enforcement.Offence
  end

  identities do
    # Composite unique constraint: A notice is uniquely identified by (regulator_id, agency_id)
    # This prevents duplicate notices from being created during scraping
    # and ensures cross-agency IDs don't conflict (HSE uses 9-digit, EA uses 8-digit)
    # Only applies when regulator_id is not NULL and not empty string
    identity(
      :unique_regulator_per_agency,
      [:regulator_id, :agency_id],
      where: expr(not is_nil(regulator_id) and regulator_id != "")
    )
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
         {EhsEnforcement.Enforcement.Offence, :notice_id},
         {EhsEnforcement.Enforcement.Enrichment, :notice_id}
       ]},
      on: [:destroy]
    )
  end

  actions do
    defaults([:read, :destroy])

    read :read_archived do
      description "Reads archived rows too (excluded from the archive filter)"
    end

    update :correct_dates do
      description "Set dates a scraper missed (mix ehs.backfill_dates); nothing else"
      accept([:notice_date, :offence_action_date])
    end

    update :unarchive do
      description "Restore an archived row"
      accept([])
      require_atomic?(false)
      change(set_attribute(:archived_at, nil))

      validate(
        {EhsEnforcement.Enforcement.Validations.NoArchivedParents,
         parents: [
           {EhsEnforcement.Enforcement.Agency, :agency_id},
           {EhsEnforcement.Enforcement.Offender, :offender_id}
         ]}
      )
    end

    destroy :purge do
      description "A real delete, for test fixtures"
    end

    create :create do
      primary?(true)

      accept([
        :regulator_id,
        :regulator_ref_number,
        :notice_date,
        :operative_date,
        :compliance_date,
        :notice_body,
        :offence_action_type,
        :offence_action_date,
        :url,
        :offence_breaches,
        :penalty_amount,
        :notice_status,
        :premises_type,
        :last_synced_at,
        :regulator_event_reference,
        :environmental_impact,
        :environmental_receptor,
        :legal_act,
        :legal_section,
        :regulator_function
      ])

      argument(:agency_code, :atom)
      argument(:offender_attrs, :map)
      argument(:agency_id, :uuid)
      argument(:offender_id, :uuid)

      change(fn changeset, context ->
        cond do
          # Direct IDs provided
          Ash.Changeset.get_argument(changeset, :agency_id) &&
              Ash.Changeset.get_argument(changeset, :offender_id) ->
            agency_id = Ash.Changeset.get_argument(changeset, :agency_id)
            offender_id = Ash.Changeset.get_argument(changeset, :offender_id)

            changeset
            |> Ash.Changeset.force_change_attribute(:agency_id, agency_id)
            |> Ash.Changeset.force_change_attribute(:offender_id, offender_id)

          # Code and attrs provided
          Ash.Changeset.get_argument(changeset, :agency_code) &&
              Ash.Changeset.get_argument(changeset, :offender_attrs) ->
            # Run-time lookups, in a hook so they get the actor the create runs
            # with, even when the changeset was built without one (#29)
            Ash.Changeset.before_action(changeset, fn changeset ->
              actor = EhsEnforcement.Admin.Actor.of(changeset, context)
              agency_code = Ash.Changeset.get_argument(changeset, :agency_code)
              offender_attrs = Ash.Changeset.get_argument(changeset, :offender_attrs)

              # Look up agency by code
              case EhsEnforcement.Enforcement.get_agency_by_code(agency_code, actor: actor) do
                {:ok, agency} when not is_nil(agency) ->
                  # Find or create offender
                  # Extract review candidates if present (from Companies House matching)
                  {clean_offender_attrs, review_candidates} =
                    Map.pop(offender_attrs, :__review_candidates__)

                  case EhsEnforcement.Enforcement.Offender.find_or_create_offender(
                         clean_offender_attrs || offender_attrs,
                         actor
                       ) do
                    {:ok, offender} ->
                      # If we have review candidates, create a review record
                      if review_candidates && is_list(review_candidates) do
                        case EhsEnforcement.Agencies.Hse.OffenderBuilder.create_medium_confidence_review(
                               offender,
                               review_candidates,
                               actor
                             ) do
                          {:ok, _review} ->
                            # Successfully created review record
                            :ok

                          {:error, review_error} ->
                            # Log error but don't fail notice creation
                            require Logger

                            Logger.error(
                              "Failed to create review record for offender #{offender.id}: #{inspect(review_error)}"
                            )
                        end
                      end

                      changeset
                      |> Ash.Changeset.force_change_attribute(:agency_id, agency.id)
                      |> Ash.Changeset.force_change_attribute(:offender_id, offender.id)

                    {:error, _} ->
                      Ash.Changeset.add_error(changeset, "Failed to create offender")
                  end

                {:ok, nil} ->
                  Ash.Changeset.add_error(changeset, "Agency not found: #{agency_code}")

                {:error, _} ->
                  Ash.Changeset.add_error(changeset, "Error looking up agency: #{agency_code}")
              end
            end)

          true ->
            Ash.Changeset.add_error(
              changeset,
              "Must provide either agency_id/offender_id or agency_code/offender_attrs"
            )
        end
      end)

      # Adds the notice's agency to the offender's agencies, in this transaction (#26)
      change(
        after_action(fn changeset, record, context ->
          EhsEnforcement.Enforcement.OffenderAgencies.add(record, changeset, context)
        end)
      )
    end

    update :update do
      primary?(true)

      accept([
        :regulator_id,
        :regulator_ref_number,
        :notice_date,
        :operative_date,
        :compliance_date,
        :notice_body,
        :offence_action_type,
        :offence_action_date,
        :url,
        :offence_breaches,
        :penalty_amount,
        :notice_status,
        :premises_type,
        :last_synced_at,
        :regulator_event_reference,
        :environmental_impact,
        :environmental_receptor,
        :legal_act,
        :legal_section,
        :regulator_function
      ])
    end

    action :scrape_sepa_penalties, :map do
      description("Scheduled scraping of SEPA penalties - monthly full scrape")

      argument(:section, :atom, default: :all)

      run(fn input, context ->
        EhsEnforcement.Enforcement.ScheduledScrapes.sepa(input.arguments, context.actor)
      end)
    end

    # ============================================================================
    # CAA Undertakings Scraping Actions
    # ============================================================================

    action :scrape_caa_undertakings, :map do
      description("Scheduled scraping of CAA undertakings - monthly scrape of HTML page")

      run(fn input, context ->
        EhsEnforcement.Enforcement.ScheduledScrapes.caa(
          :undertakings,
          input.arguments,
          context.actor
        )
      end)
    end

    # ============================================================================
    # FRA Fire Safety Notices Scraping Actions
    # ============================================================================

    action :scrape_fra_notices, :map do
      description(
        "Scheduled scraping of FRA fire safety notices - weekly scrape of NFCC register"
      )

      argument(:since_date, :date, default: nil)
      argument(:notice_type, :string, default: nil)

      run(fn input, context ->
        EhsEnforcement.Enforcement.ScheduledScrapes.agency(:fra, input.arguments, context.actor)
      end)
    end
  end

  oban do
    domain(EhsEnforcement.Enforcement)

    scheduled_actions do
      # Monthly on the 1st at 5 AM
      schedule :monthly_scrape_sepa, "0 5 1 * *" do
        action(:scrape_sepa_penalties)
        queue(:scraping)
        max_attempts(3)
        worker_module_name(EhsEnforcement.Enforcement.Notice.AshOban.Worker.MonthlyScrapeSepa)
      end

      # Monthly on the 15th at 7 AM (after CAA prosecutions)
      schedule :monthly_scrape_caa_undertakings, "0 7 15 * *" do
        action(:scrape_caa_undertakings)
        queue(:scraping)
        max_attempts(3)
        worker_module_name(EhsEnforcement.Enforcement.Notice.AshOban.Worker.MonthlyScrapeCAA)
      end

      # Weekly on Wednesday at 6 AM
      schedule :weekly_scrape_fra, "0 6 * * 3" do
        action(:scrape_fra_notices)
        queue(:scraping)
        max_attempts(3)
        worker_module_name(EhsEnforcement.Enforcement.Notice.AshOban.Worker.WeeklyScrapeFra)
      end
    end
  end

  code_interface do
    define(:create)
    define(:scrape_sepa_penalties)
    define(:scrape_caa_undertakings)
    define(:scrape_fra_notices)
  end
end
