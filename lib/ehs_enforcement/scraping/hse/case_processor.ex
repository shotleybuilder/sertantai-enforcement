defmodule EhsEnforcement.Scraping.Hse.CaseProcessor do
  @moduledoc """
  HSE case processing pipeline - transforms scraped data for Ash resource creation.

  Handles:
  - Data transformation from HSE format to Ash resource format
  - Integration with existing Breaches module for legislation linking
  - Offender matching/creation using existing OffenderMatcher
  - Validation and error handling following Ash patterns
  """

  require Logger
  require Ash.Query

  alias EhsEnforcement.Agencies.Hse.OffenderBuilder
  alias EhsEnforcement.Enforcement
  alias EhsEnforcement.Enforcement.BreachParser
  alias EhsEnforcement.Enforcement.LegislationMatcher
  alias EhsEnforcement.Scraping.Hse.CaseScraper.ScrapedCase

  @hse_agency_code :hse

  defmodule ProcessedCase do
    @moduledoc "Struct representing a case ready for Ash resource creation"

    @derive Jason.Encoder
    defstruct [
      :regulator_id,
      :agency_code,
      :offender_attrs,
      :offence_result,
      :offence_fine,
      :offence_costs,
      :offence_action_date,
      :offence_hearing_date,
      :offence_breaches,
      :offence_breaches_clean,
      :offence_lrt,
      :regulator_function,
      :regulator_url,
      :related_cases,
      :offence_action_type,
      :source_metadata
    ]
  end

  @doc """
  Process a single scraped case into format ready for Ash resource creation.

  Returns {:ok, %ProcessedCase{}} or {:error, reason}
  """
  def process_case(%ScrapedCase{} = scraped_case, actor) do
    Logger.debug("Processing scraped case: #{scraped_case.regulator_id}")

    try do
      processed = %ProcessedCase{
        regulator_id: scraped_case.regulator_id,
        agency_code: @hse_agency_code,
        offender_attrs: build_offender_attrs(scraped_case, actor),
        offence_result: scraped_case.offence_result,
        offence_fine: scraped_case.offence_fine,
        offence_costs: scraped_case.offence_costs,
        offence_action_date: scraped_case.offence_action_date,
        offence_hearing_date: scraped_case.offence_hearing_date,
        offence_breaches: scraped_case.offence_breaches,
        regulator_function: scraped_case.regulator_function,
        regulator_url: build_regulator_url(scraped_case.regulator_id),
        related_cases: scraped_case.related_cases,
        offence_action_type: "Court Case",
        source_metadata: build_source_metadata(scraped_case)
      }

      # Process breaches with legislation linking if breaches exist
      processed_with_breaches =
        case scraped_case.offence_breaches do
          breaches when is_list(breaches) and breaches != [] ->
            process_breaches(processed, breaches)

          breach when is_binary(breach) and breach != "" ->
            process_breaches(processed, [breach])

          _ ->
            processed
        end

      Logger.debug("Successfully processed case: #{scraped_case.regulator_id}")
      {:ok, processed_with_breaches}
    rescue
      error ->
        Logger.error("Failed to process case #{scraped_case.regulator_id}: #{inspect(error)}")
        {:error, {:processing_error, error}}
    end
  end

  @doc """
  Process multiple scraped cases in batch.

  Returns {:ok, [%ProcessedCase{}]} or {:error, reason}
  """
  def process_cases(scraped_cases, actor) when is_list(scraped_cases) do
    Logger.info("Processing #{length(scraped_cases)} scraped cases")

    try do
      processed_cases =
        Enum.reduce_while(scraped_cases, [], fn scraped_case, acc ->
          case process_case(scraped_case, actor) do
            {:ok, processed_case} ->
              {:cont, [processed_case | acc]}

            {:error, reason} ->
              Logger.warning("Skipping case #{scraped_case.regulator_id}: #{inspect(reason)}")
              # Continue processing other cases
              {:cont, acc}
          end
        end)

      successful_count = length(processed_cases)
      Logger.info("Successfully processed #{successful_count}/#{length(scraped_cases)} cases")

      {:ok, Enum.reverse(processed_cases)}
    rescue
      error -> {:error, {:batch_processing_error, error}}
    end
  end

  @doc """
  Process a single scraped case and create Ash resource immediately.

  Optimized for real-time scraping where each case should be saved individually.
  Returns {:ok, case} or {:error, reason}
  """
  def process_and_create_case(%ScrapedCase{} = scraped_case, actor) do
    Logger.debug("🔄 Processing and creating case: #{scraped_case.regulator_id}")

    with {:ok, processed_case} <-
           (
             Logger.debug("📝 About to process case: #{scraped_case.regulator_id}")
             result = process_case(scraped_case, actor)
             Logger.debug("📝 Process case result: #{inspect(result)}")
             result
           ),
         {:ok, case_record} <-
           (
             Logger.debug("💾 About to create case: #{processed_case.regulator_id}")
             result = create_case(processed_case, actor)
             Logger.debug("💾 Create case result: #{inspect(result)}")
             result
           ),
         {:ok, _offences} <-
           (
             Logger.debug("🔗 About to create offences for case: #{case_record.id}")
             result = create_offences_if_new(case_record, scraped_case.offence_breaches, actor)
             Logger.debug("🔗 Create offences result: #{inspect(result)}")
             result
           ) do
      Logger.info("✅ Successfully processed and created case: #{case_record.regulator_id}")
      {:ok, case_record}
    else
      {:error, reason} = error ->
        # Only log as error if it's not a duplicate case
        unless duplicate_error?(reason) or match?({:update_failed, _}, reason) do
          Logger.error(
            "❌ Failed to process and create case #{scraped_case.regulator_id}: #{inspect(reason)}"
          )
        end

        error
    end
  end

  @doc """
  Create Offence resources from breach data for an HSE case.

  Parses breach text, finds/creates legislation, and creates linked Offence records.
  Returns {:ok, offences} or {:error, reason}
  """
  def create_case_offences(case_record, breach_data, actor)

  def create_case_offences(_case_record, nil, _actor), do: {:ok, []}
  def create_case_offences(_case_record, "", _actor), do: {:ok, []}
  def create_case_offences(_case_record, [], _actor), do: {:ok, []}

  def create_case_offences(case_record, breach_data, actor) when is_list(breach_data) do
    Logger.debug(
      "Creating #{length(breach_data)} offences for HSE case: #{case_record.regulator_id}"
    )

    # Parse all breaches and extract legislation
    parsed_breaches = BreachParser.parse_breaches(breach_data)

    # Create offence records with legislation linking, filtering out those without legislation
    offences_data =
      Enum.reduce(parsed_breaches, [], fn parsed, acc ->
        # Find or create legislation for this breach
        case LegislationMatcher.find_or_create_from_breach(
               parsed.offence_description,
               actor: actor
             ) do
          {:ok, nil} ->
            Logger.warning(
              "Skipping offence without legislation reference: #{String.slice(parsed.offence_description, 0..50)}..."
            )

            acc

          {:ok, legislation_id} ->
            # Build offence attributes
            offence_attrs =
              %{
                case_id: case_record.id,
                offence_description: parsed.offence_description,
                legislation_part: parsed.legislation_part,
                legislation_id: legislation_id,
                fine: parsed.fine,
                sequence_number: parsed.sequence_number
              }
              # Filter out nil values
              |> Enum.reject(fn {_k, v} -> is_nil(v) end)
              |> Map.new()

            [offence_attrs | acc]

          {:error, reason} ->
            Logger.error("Failed to find/create legislation for breach: #{inspect(reason)}")

            acc
        end
      end)
      |> Enum.reverse()

    # If no valid offences, return success with empty list
    if offences_data == [] do
      Logger.info(
        "No offences with valid legislation found for HSE case: #{case_record.regulator_id}"
      )

      {:ok, []}
    else
      # Bulk create offences
      case Ash.bulk_create(offences_data, Enforcement.Offence, :create, actor: actor) do
        %Ash.BulkResult{status: :success} = _bulk_result ->
          Logger.info(
            "Successfully created #{length(offences_data)} offences for HSE case: #{case_record.regulator_id}"
          )

          {:ok, offences_data}

        %Ash.BulkResult{status: :error} = bulk_result ->
          Logger.error(
            "Failed to create offences for HSE case #{case_record.regulator_id}: #{inspect(bulk_result.errors)}"
          )

          {:error, bulk_result.errors}
      end
    end
  end

  def create_case_offences(case_record, breach_text, actor) when is_binary(breach_text) do
    # Convert semicolon-separated string to list
    breach_list = String.split(breach_text, ";") |> Enum.map(&String.trim/1)
    create_case_offences(case_record, breach_list, actor)
  end

  @doc """
  Create Ash case resource from processed case data.

  Returns {:ok, case} or {:error, ash_error}
  """
  def create_case(%ProcessedCase{} = processed_case, actor) do
    Logger.debug("Creating Ash case resource for: #{processed_case.regulator_id}")

    case_attrs = %{
      agency_code: processed_case.agency_code,
      regulator_id: processed_case.regulator_id,
      offender_attrs: processed_case.offender_attrs,
      offence_result: processed_case.offence_result,
      offence_fine: processed_case.offence_fine,
      offence_costs: processed_case.offence_costs,
      offence_action_date: processed_case.offence_action_date,
      offence_hearing_date: processed_case.offence_hearing_date,
      offence_breaches: processed_case.offence_breaches,
      regulator_function: processed_case.regulator_function,
      regulator_url: processed_case.regulator_url,
      related_cases: processed_case.related_cases,
      offence_action_type: processed_case.offence_action_type
    }

    # Add actor context if provided
    create_opts = [actor: actor]

    case Enforcement.create_case(case_attrs, create_opts) do
      {:ok, case_record} ->
        Logger.info("Successfully created case: #{case_record.regulator_id}")
        {:ok, Ash.Resource.put_metadata(case_record, :scrape_result, :created)}

      {:error, ash_error} ->
        # Handle duplicate by updating existing case with new scraping data
        if duplicate_error?(ash_error) do
          handle_duplicate_case_update(processed_case, case_attrs, ash_error, actor)
        else
          Logger.error(
            "Failed to create case #{processed_case.regulator_id}: #{inspect(ash_error)}"
          )

          {:error, ash_error}
        end
    end
  end

  @doc """
  Create multiple Ash case resources from processed cases using bulk operations.

  Returns {:ok, result} with summary stats or {:error, reason}
  """
  def create_cases(processed_cases, actor) when is_list(processed_cases) do
    Logger.info("📋 Processing #{length(processed_cases)} cases for database creation")

    # Convert processed cases to format expected by bulk_create action
    cases_data = Enum.map(processed_cases, &processed_case_to_attrs/1)

    # Filter out cases that already exist using efficient duplicate detection
    regulator_ids = Enum.map(processed_cases, & &1.regulator_id)

    case Ash.read(
           Enforcement.Case,
           action: :duplicate_detection,
           regulator_ids: regulator_ids,
           actor: actor
         ) do
      {:ok, existing_cases} ->
        existing_ids = MapSet.new(existing_cases, & &1.regulator_id)

        new_cases_data =
          Enum.reject(cases_data, fn case_data ->
            MapSet.member?(existing_ids, case_data[:regulator_id])
          end)

        skipped_count = length(cases_data) - length(new_cases_data)

        if skipped_count > 0 do
          Logger.info("⏭️ Skipped #{skipped_count} existing cases")
        end

        Logger.info("💾 Creating #{length(new_cases_data)} new cases")

        # Use bulk_create for performance if we have cases to create
        if new_cases_data != [] do
          create_cases_bulk(new_cases_data, processed_cases, actor, skipped_count)
        else
          Logger.info("No new cases to create")

          {:ok,
           %{
             created: [],
             errors: [],
             stats: %{created_count: 0, error_count: 0, skipped_count: skipped_count}
           }}
        end

      {:error, _duplicate_check_error} ->
        Logger.warning("Duplicate detection failed, falling back to individual case creation")
        create_cases_individual(processed_cases, actor)
    end
  end

  # Private functions

  # A known case: update our HSE copy with the new scraping data (#41). The
  # lookup is HSE's own (an EA case can share the regulator_id), and the
  # result says what happened: {:ok, case} marked :updated, or
  # {:error, {:update_failed, reason}}.
  defp handle_duplicate_case_update(processed_case, case_attrs, _ash_error, actor) do
    Logger.debug(
      "Case already exists, updating with :update_from_scraping: #{processed_case.regulator_id}"
    )

    case EhsEnforcement.Enforcement.Case
         |> Ash.Query.filter(regulator_id == ^processed_case.regulator_id and agency.code == :hse)
         |> Ash.read_one(actor: actor) do
      {:ok, %EhsEnforcement.Enforcement.Case{} = existing_case} ->
        update_existing_case_with_scraping_data(existing_case, case_attrs, actor)

      {:ok, nil} ->
        update_failed(processed_case, :not_found)

      {:error, query_error} ->
        update_failed(processed_case, query_error)
    end
  end

  # The fields HSE changes after first sight; the offences are left as they are
  # (Jason, 2026-12-25: #41)
  defp update_existing_case_with_scraping_data(existing_case, case_attrs, actor) do
    update_attrs = %{
      offence_result: case_attrs.offence_result,
      offence_fine: case_attrs.offence_fine,
      offence_costs: case_attrs.offence_costs,
      offence_hearing_date: case_attrs.offence_hearing_date,
      offence_breaches: case_attrs.offence_breaches,
      url: case_attrs.regulator_url,
      related_cases: case_attrs.related_cases
    }

    case Enforcement.update_case_from_scraping(existing_case, update_attrs, actor: actor) do
      {:ok, updated_case} ->
        Logger.info(
          "Updated existing case via :update_from_scraping: #{updated_case.regulator_id}"
        )

        {:ok, Ash.Resource.put_metadata(updated_case, :scrape_result, :updated)}

      {:error, update_error} ->
        update_failed(existing_case, update_error)
    end
  end

  defp update_failed(record, reason) do
    Logger.error("Failed to update existing case #{record.regulator_id}: #{inspect(reason)}")
    {:error, {:update_failed, reason}}
  end

  # A new case gets its offences; an updated one keeps the ones it has
  defp create_offences_if_new(case_record, breaches, actor) do
    case case_record.__metadata__[:scrape_result] do
      :updated -> {:ok, []}
      _ -> create_case_offences(case_record, breaches, actor)
    end
  end

  defp build_offender_attrs(%ScrapedCase{} = scraped_case, actor) do
    base_attrs = OffenderBuilder.build_offender_attrs(scraped_case, :case)

    # Attempt to match Companies House registration number
    case OffenderBuilder.match_companies_house_number(base_attrs, actor) do
      {:ok, enhanced_attrs, :needs_review, candidates} ->
        # Medium confidence match - log candidates for manual review
        # TODO: Store review candidates in a separate review table
        Logger.info(
          "Medium confidence Companies House match for #{enhanced_attrs.name}: #{length(candidates)} candidates found"
        )

        enhanced_attrs

      {:ok, enhanced_attrs} ->
        # High confidence match or no match
        enhanced_attrs

      {:error, _reason} ->
        # On error, fall back to base attrs (error already logged)
        base_attrs
    end
  end

  defp build_regulator_url(regulator_id) do
    EhsEnforcement.Scraping.Hse.Api.case_url(regulator_id)
  end

  defp build_source_metadata(%ScrapedCase{} = scraped_case) do
    %{
      scraped_at: scraped_case.scrape_timestamp,
      source_page: scraped_case.page_number,
      scraper_version: "1.0",
      source: "hse_website"
    }
  end

  defp process_breaches(%ProcessedCase{} = processed_case, breaches) when is_list(breaches) do
    Logger.debug(
      "Processing #{length(breaches)} breaches for case #{processed_case.regulator_id}"
    )

    try do
      # Process breaches locally (simplified from legacy Breaches.enum_breaches)
      processed_breach_data = process_breaches_locally(breaches)

      # Extract the processed breach information
      %{
        processed_case
        | offence_breaches: processed_breach_data.offence_breaches,
          offence_breaches_clean: processed_breach_data.offence_breaches_clean,
          offence_lrt: processed_breach_data.offence_lrt
      }
    rescue
      error ->
        Logger.warning(
          "Failed to process breaches for case #{processed_case.regulator_id}: #{inspect(error)}"
        )

        # Return original case if breach processing fails
        processed_case
    end
  end

  # Helper functions for bulk operations

  defp processed_case_to_attrs(%ProcessedCase{} = processed_case) do
    %{
      agency_code: processed_case.agency_code,
      regulator_id: processed_case.regulator_id,
      offender_attrs: processed_case.offender_attrs,
      offence_result: processed_case.offence_result,
      offence_fine: processed_case.offence_fine,
      offence_costs: processed_case.offence_costs,
      offence_action_date: processed_case.offence_action_date,
      offence_hearing_date: processed_case.offence_hearing_date,
      offence_breaches: processed_case.offence_breaches,
      regulator_function: processed_case.regulator_function,
      regulator_url: processed_case.regulator_url,
      related_cases: processed_case.related_cases,
      offence_action_type: processed_case.offence_action_type
    }
  end

  defp create_cases_bulk(cases_data, _processed_cases, actor, skipped_count) do
    Logger.info("Using bulk_create for #{length(cases_data)} cases")

    case Enforcement.Case.bulk_create(%{cases_data: cases_data, batch_size: 50}, actor: actor) do
      {:ok, _bulk_result} ->
        Logger.info("Bulk create completed successfully")

        {:ok,
         %{
           # bulk_create doesn't return individual records
           created: [],
           errors: [],
           stats: %{
             # Assuming all succeeded
             created_count: length(cases_data),
             error_count: 0,
             skipped_count: skipped_count
           }
         }}

      {:error, bulk_error} ->
        Logger.error("Bulk create failed: #{inspect(bulk_error)}")
        {:error, bulk_error}
    end
  end

  defp create_cases_individual(processed_cases, actor) do
    Logger.info("Using individual case creation for #{length(processed_cases)} cases")

    results =
      Enum.reduce(processed_cases, %{created: [], errors: []}, fn processed_case, acc ->
        case create_case(processed_case, actor) do
          {:ok, case_record} ->
            %{acc | created: [case_record | acc.created]}

          {:error, error} ->
            error_info = %{regulator_id: processed_case.regulator_id, error: error}
            %{acc | errors: [error_info | acc.errors]}
        end
      end)

    created_count = length(results.created)
    error_count = length(results.errors)

    Logger.info(
      "Individual case creation complete: #{created_count} created, #{error_count} errors"
    )

    if error_count > 0 do
      Logger.warning("Errors creating cases: #{inspect(results.errors)}")
    end

    {:ok,
     %{
       created: Enum.reverse(results.created),
       errors: Enum.reverse(results.errors),
       stats: %{created_count: created_count, error_count: error_count, skipped_count: 0}
     }}
  end

  # Local implementations to replace legacy Common/Breaches modules

  defp process_breaches_locally(breaches) when is_list(breaches) do
    # Simplified breach processing - just concatenate and clean
    breaches_text = Enum.join(breaches, "; ")

    %{
      offence_breaches: breaches_text,
      offence_breaches_clean: String.trim(breaches_text),
      # Legislation linking would go here
      offence_lrt: nil
    }
  end

  @doc """
  Whether an error is the "case already exists" one. `process_and_create_case/2`
  returns it after updating the existing case (`:update_from_scraping`), so a
  caller can count it as an update.
  """
  @spec duplicate_error?(term()) :: boolean()
  def duplicate_error?(%Ash.Error.Invalid{errors: errors}) do
    Enum.any?(errors, fn
      # The identity unique_case_per_agency is [agency_id, regulator_id], so
      # Postgres names agency_id; match the constraint, whichever field it names
      %{private_vars: private_vars} = error when is_list(private_vars) ->
        private_vars[:constraint] == "cases_unique_case_per_agency_index" or
          taken_regulator_id?(error)

      error ->
        taken_regulator_id?(error)
    end)
  end

  def duplicate_error?(_), do: false

  defp taken_regulator_id?(%{field: :regulator_id, message: message}) when is_binary(message),
    do:
      String.contains?(message, "already been taken") or
        String.contains?(message, "already exists")

  defp taken_regulator_id?(_), do: false
end
