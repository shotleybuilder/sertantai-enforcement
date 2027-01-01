defmodule EhsEnforcement.Scraping.Api.SepaCoordinator do
  @moduledoc """
  Direct coordinator for SEPA penalty scraping via API.

  SEPA publishes all enforcement data on a single page, so this coordinator
  is simpler than HSE/EA - no pagination or date ranges needed.

  Implements workflow:
  1. Scrape single page → Get all penalties/undertakings/costs recovery
  2. Filter against DB → Identify new/updated/existing
  3. Process and save → Create Notice records
  4. Broadcast progress → SSE streaming to frontend
  """

  require Logger
  require Ash.Query

  alias EhsEnforcement.Enforcement.Notice
  alias EhsEnforcement.Scraping.Sepa.{SepaPenaltyProcessor, SepaPenaltyScraper}
  alias Phoenix.PubSub

  @doc """
  Scrape SEPA penalties with full workflow.

  ## Parameters
    - session_id: UUID for this scraping session
    - section: Section filter - "all", "penalties", "undertakings", "costs_recovery"
    - actor: User performing the scraping (for Ash authorization)

  ## Returns
    - {:ok, %{created: count, updated: count}}
    - {:error, reason}
  """
  def scrape_batch(session_id, section \\ "all", actor \\ nil) do
    actor = EhsEnforcement.Admin.Actor.or_system(actor, "scrape:sepa")

    section_atom = parse_section(section)

    Logger.info("Starting SEPA penalty scraping",
      session_id: session_id,
      section: section_atom
    )

    try do
      # PHASE 1: Scrape single page
      _ =
        broadcast_progress(session_id, %{
          phase: "scraping_page",
          message: "Fetching SEPA enforcement data..."
        })

      scraped_records = scrape_page(session_id, section_atom)

      Logger.info("Phase 1 complete: Scraped #{length(scraped_records)} records")

      {created_count, updated_count, existing_count} =
        save_records(session_id, scraped_records, actor)

      Logger.info("Phase 3 complete: Created #{created_count}, Updated #{updated_count}")

      # Broadcast completion
      _ =
        broadcast_completed(session_id, %{
          records_found: length(scraped_records),
          records_existing: existing_count,
          records_created: created_count,
          records_updated: updated_count
        })

      {:ok, %{created: created_count, updated: updated_count}}
    rescue
      error ->
        Logger.error("SEPA penalty scraping failed: #{inspect(error)}")
        _ = broadcast_error(session_id, %{message: "Scraping failed: #{inspect(error)}"})
        {:error, error}
    end
  end

  # ============================================================================
  # PHASE 1: Scrape Single Page
  # ============================================================================

  defp scrape_page(session_id, section_atom) do
    case SepaPenaltyScraper.scrape_all(section: section_atom) do
      {:ok, records} ->
        _ =
          broadcast_progress(session_id, %{
            phase: "scraping_page",
            records_scraped: length(records)
          })

        records

      {:error, reason} ->
        Logger.warning("SEPA scraping failed: #{inspect(reason)}")
        _ = broadcast_error(session_id, %{message: "Scraping error: #{inspect(reason)}"})
        []
    end
  end

  # ============================================================================
  # PHASE 2: Filter Against DB (Single Batch Query)
  # ============================================================================

  @doc false
  # Phases 2 and 3 for a list of scraped records, without the page fetch, so
  # tests can drive them. Returns {created, updated, existing}.
  def save_records(session_id, scraped_records, actor) do
    _ =
      broadcast_progress(session_id, %{
        phase: "filtering",
        records_found: length(scraped_records)
      })

    {new_records, updated_records, existing_records} = filter_against_db(scraped_records, actor)

    to_process = new_records ++ updated_records

    _ =
      broadcast_progress(session_id, %{
        phase: "filtering",
        records_to_process: length(to_process),
        records_existing: length(existing_records)
      })

    Logger.info(
      "Phase 2 complete: #{length(new_records)} new, #{length(updated_records)} updated, #{length(existing_records)} existing"
    )

    # PHASE 3: Process and save records one-by-one (real-time progress)
    _ =
      broadcast_progress(session_id, %{
        phase: "processing_records",
        records_to_process: length(to_process)
      })

    {created, updated} = process_and_save_penalties(session_id, to_process, actor)
    {created, updated, length(existing_records)}
  end

  defp filter_against_db(scraped_records, actor) do
    processed =
      Enum.flat_map(scraped_records, fn record ->
        case SepaPenaltyProcessor.process_penalty(record) do
          {:ok, processed} -> [{record, processed}]
          _ -> []
        end
      end)

    # Single batch query for the SEPA notices these records may already be
    existing_map = stored_notices(processed, actor)

    {processed, split?} = split_shared_ids(processed, existing_map)
    warn_shared_ids(processed)

    existing_map =
      if split?, do: Map.merge(existing_map, stored_notices(processed, actor)), else: existing_map

    # Categorize: new, updated, or existing (no change)
    Enum.reduce(processed, {[], [], []}, fn {record, p}, {new, updated, existing} ->
      case stored_notice(existing_map, p) do
        nil ->
          {[record | new], updated, existing}

        existing_notice ->
          if needs_update?(record, existing_notice) do
            {new, [record | updated], existing}
          else
            {new, updated, [record | existing]}
          end
      end
    end)
  end

  # The same match as SepaPenaltyProcessor.existing_notice/2, from the batch:
  # the notice's own ID, or else its pre-#31 ID with the same action type.
  defp stored_notice(existing_map, p) do
    case Map.get(existing_map, p.regulator_id) do
      nil when p.legacy_regulator_id != p.regulator_id ->
        case Map.get(existing_map, p.legacy_regulator_id) do
          %{offence_action_type: type} = notice when type == p.offence_action_type -> notice
          _ -> nil
        end

      notice ->
        notice
    end
  end

  defp stored_notices(processed, actor) do
    ids =
      processed
      |> Enum.flat_map(fn {_record, p} -> [p.regulator_id, p.legacy_regulator_id] end)
      |> Enum.uniq()

    Notice
    |> Ash.Query.filter(regulator_id in ^ids and agency.code == :sepa)
    |> Ash.read!(actor: actor)
    |> Map.new(&{&1.regulator_id, &1})
  end

  # Penalties for one person on one date share an ID (`sepa_<date>_<name
  # hash>`). In each such group, one record keeps the plain ID: the one the
  # notice stored under it holds (same offence details), else the first in a
  # stable order. Every other record gets an ID discriminator, so it is found
  # and stored under its own ID. Stored IDs never change.
  defp split_shared_ids(processed, existing_map) do
    keepers =
      processed
      |> Enum.group_by(fn {_record, p} -> p.regulator_id end)
      |> Enum.filter(fn {_id, members} -> length(members) > 1 end)
      |> Map.new(fn {id, members} -> {id, keeper(members, existing_map)} end)

    split =
      Enum.map(processed, fn {record, p} = entry ->
        case Map.fetch(keepers, p.regulator_id) do
          {:ok, ^record} -> entry
          {:ok, _keeper} -> discriminate(entry)
          :error -> entry
        end
      end)

    Enum.each(keepers, fn {id, _keeper} ->
      Logger.info("SEPA: scraped records share regulator_id #{id}; the others get their own IDs")
    end)

    {split, keepers != %{}}
  end

  defp keeper([{_record, p} | _] = members, existing_map) do
    sorted = Enum.sort_by(members, fn {record, _p} -> sort_key(record) end)

    {record, _p} =
      case stored_notice(existing_map, p) do
        nil -> hd(sorted)
        stored -> Enum.find(sorted, hd(sorted), &(elem(&1, 1).notice_body == stored.notice_body))
      end

    record
  end

  defp sort_key(record),
    do: {record.offence_details || "", SepaPenaltyProcessor.id_discriminator(record)}

  defp discriminate({record, _p} = entry) do
    record = %{record | id_discriminator: SepaPenaltyProcessor.id_discriminator(record)}

    case SepaPenaltyProcessor.process_penalty(record) do
      {:ok, processed} -> {record, processed}
      _ -> entry
    end
  end

  defp warn_shared_ids(processed) do
    processed
    |> Enum.frequencies_by(fn {_record, p} -> p.regulator_id end)
    |> Enum.each(fn
      {id, count} when count > 1 ->
        Logger.warning(
          "SEPA: #{count} scraped records share regulator_id #{id}; only one is kept"
        )

      _ ->
        :ok
    end)
  end

  # Update if the amount differs (nil-safe, and blind to the decimal's scale)
  defp needs_update?(scraped_record, existing_notice) do
    not same_amount?(scraped_record.penalty_amount, existing_notice.penalty_amount)
  end

  defp same_amount?(nil, nil), do: true
  defp same_amount?(%Decimal{} = a, %Decimal{} = b), do: Decimal.equal?(a, b)
  defp same_amount?(_, _), do: false

  # ============================================================================
  # PHASE 3: Process and Save Records One-by-One (Real-time Progress)
  # ============================================================================

  defp process_and_save_penalties(session_id, records_to_process, actor) do
    records_to_process
    |> Enum.with_index()
    |> Enum.reduce({0, 0}, fn {record, index}, counts ->
      {new_created, new_updated} = count_saved(counts, save_penalty(session_id, record, actor))

      # Broadcast real-time progress after each save
      _ =
        broadcast_progress(session_id, %{
          phase: "processing_records",
          records_processed: index + 1,
          records_created: new_created,
          records_updated: new_updated
        })

      # Broadcast individual record processed
      _ = broadcast_record_processed(session_id, record)

      {new_created, new_updated}
    end)
  end

  defp save_penalty(session_id, record, actor) do
    case SepaPenaltyProcessor.upsert_penalty(record, actor) do
      {:ok, result, _notice} ->
        result

      {:error, reason} ->
        Logger.warning("Failed to save SEPA penalty: #{inspect(reason)}")

        _ =
          broadcast_error(session_id, %{
            name: record.name_and_address,
            message: inspect(reason)
          })

        :error
    end
  end

  defp count_saved({created, updated}, :created), do: {created + 1, updated}
  defp count_saved({created, updated}, :updated), do: {created, updated + 1}
  defp count_saved(counts, :error), do: counts

  # ============================================================================
  # Helper Functions
  # ============================================================================

  defp parse_section("all"), do: :all
  defp parse_section("penalties"), do: :penalties
  defp parse_section("undertakings"), do: :undertakings
  defp parse_section("costs_recovery"), do: :costs_recovery
  defp parse_section(_), do: :all

  # ============================================================================
  # PubSub Broadcasting (for SSE)
  # ============================================================================

  defp broadcast_progress(session_id, data) do
    PubSub.broadcast(
      EhsEnforcement.PubSub,
      "scrape_session:#{session_id}",
      {:progress, data}
    )
  end

  defp broadcast_record_processed(session_id, record) do
    PubSub.broadcast(
      EhsEnforcement.PubSub,
      "scrape_session:#{session_id}",
      {:record_processed,
       %{
         name: record.name_and_address,
         penalty_type: record.penalty_type,
         section: record.section_type
       }}
    )
  end

  defp broadcast_error(session_id, error) do
    PubSub.broadcast(
      EhsEnforcement.PubSub,
      "scrape_session:#{session_id}",
      {:error, Map.put(error, :timestamp, DateTime.utc_now())}
    )
  end

  defp broadcast_completed(session_id, summary) do
    PubSub.broadcast(
      EhsEnforcement.PubSub,
      "scrape_session:#{session_id}",
      {:completed, summary}
    )
  end
end
