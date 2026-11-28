#!/usr/bin/env elixir

# Import HSE notices from Airtable export CSV
#
# Usage:
#   mix run scripts/data/import_hse_notices_from_csv.exs [csv_path] [--limit N] [--dry-run]
#
# Examples:
#   mix run scripts/data/import_hse_notices_from_csv.exs ~/Downloads/UK_Actions-EXPORT.csv
#   mix run scripts/data/import_hse_notices_from_csv.exs ~/Downloads/UK_Actions-EXPORT.csv --limit 100
#   mix run scripts/data/import_hse_notices_from_csv.exs ~/Downloads/UK_Actions-EXPORT.csv --dry-run
#
# This script imports HSE enforcement notices from an Airtable CSV export.
# It filters for rows where the id starts with "HSE_3" (notice records).
#
# CSV Columns mapped:
#   - regulator_id → notices.regulator_id
#   - regulator_url → notices.url
#   - offence_action_date → notices.offence_action_date
#   - offence_action_type → notices.offence_action_type
#   - offence_compliance_date → notices.compliance_date
#   - offence_description → notices.notice_body
#   - offence_breaches_clean → notices.offence_breaches
#   - regulator_regulator_function → notices.regulator_function (strip HSE_ prefix)
#   - offence_result → notices.notice_status
#   - offender_* fields → offenders table (find_or_create)

require Logger

alias EhsEnforcement.Enforcement

defmodule HseNoticeImporter do
  @moduledoc """
  Imports HSE enforcement notices from Airtable CSV export.
  """

  @batch_size 5
  @batch_delay_ms 500
  @record_delay_ms 50
  @hse_agency_code :hse

  def run(csv_path, opts \\ []) do
    limit = Keyword.get(opts, :limit, :all)
    dry_run = Keyword.get(opts, :dry_run, false)

    IO.puts("\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
    IO.puts("  HSE Notice Import from Airtable CSV")
    IO.puts("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
    IO.puts("  File: #{csv_path}")
    IO.puts("  Limit: #{if limit == :all, do: "No limit", else: limit}")
    IO.puts("  Mode: #{if dry_run, do: "DRY RUN (no changes)", else: "LIVE"}")
    IO.puts("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")

    unless File.exists?(csv_path) do
      IO.puts("  File not found: #{csv_path}")
      System.halt(1)
    end

    # Get HSE agency
    {:ok, hse_agency} = Enforcement.get_agency_by_code(@hse_agency_code)

    if is_nil(hse_agency) do
      IO.puts("  HSE agency not found in database. Run setup_agencies.exs first.")
      System.halt(1)
    end

    IO.puts("  HSE Agency ID: #{hse_agency.id}")

    # Pre-load existing regulator_ids to skip quickly
    IO.puts("  Loading existing HSE notice IDs from database...")
    existing_ids = load_existing_notice_ids(hse_agency.id)
    IO.puts("  Found #{MapSet.size(existing_ids)} existing notices to skip\n")

    IO.puts("  Scanning CSV for HSE notices (id starts with HSE_3)...\n")

    # Count total HSE notices first
    # Use escape_max_lines to handle multi-line fields in CSV
    total_notices =
      csv_path
      |> File.stream!()
      |> CSV.decode!(headers: true, escape_max_lines: 100)
      |> Enum.count(fn row ->
        row_id = get_row_id(row)
        is_hse_notice?(row_id)
      end)

    IO.puts("  Found #{total_notices} HSE notices in CSV")

    records_to_process =
      case limit do
        :all -> total_notices
        n when is_integer(n) -> min(n, total_notices)
      end

    IO.puts("  Processing #{records_to_process} records...\n")

    # Process notices
    start_time = System.monotonic_time(:millisecond)

    result =
      csv_path
      |> File.stream!()
      |> CSV.decode!(headers: true, escape_max_lines: 100)
      |> Stream.filter(fn row ->
        row_id = get_row_id(row)
        is_hse_notice?(row_id)
      end)
      |> Stream.take(records_to_process)
      |> Stream.with_index(1)
      |> Enum.reduce(
        %{imported: 0, updated: 0, skipped: 0, errors: [], batch: [], fast_skipped: 0},
        fn {row, index}, acc ->
          acc = process_row(row, index, hse_agency, dry_run, acc, existing_ids)

          # Progress indicator (more frequent for fast skipping)
          if rem(index, 500) == 0 do
            IO.write(
              "\r  Processed: #{index}/#{records_to_process} (skipped: #{acc.fast_skipped})"
            )
          end

          acc
        end
      )
      |> flush_batch(hse_agency, dry_run)

    end_time = System.monotonic_time(:millisecond)
    duration_sec = (end_time - start_time) / 1000

    print_summary(result, duration_sec, dry_run)
  end

  defp load_existing_notice_ids(agency_id) do
    require Ash.Query

    Enforcement.Notice
    |> Ash.Query.filter(agency_id == ^agency_id)
    |> Ash.Query.select([:regulator_id])
    |> Ash.read!()
    |> Enum.map(& &1.regulator_id)
    |> MapSet.new()
  end

  defp get_row_id(row) do
    # Handle BOM in first column name
    Map.get(row, "\uFEFFid") || Map.get(row, "id") || ""
  end

  defp is_hse_notice?(row_id) do
    # HSE notices have IDs starting with "HSE_3" (9-digit notice IDs)
    String.starts_with?(row_id, "HSE_3")
  end

  defp process_row(row, _index, hse_agency, dry_run, acc, existing_ids) do
    # Fast path: check if regulator_id already exists in pre-loaded set
    regulator_id = get_field(row, "regulator_id")

    if MapSet.member?(existing_ids, regulator_id) do
      # Already exists - skip immediately without database query or delay
      %{acc | fast_skipped: acc.fast_skipped + 1}
    else
      case parse_notice_row(row) do
        {:ok, notice_attrs, offender_attrs} ->
          if dry_run do
            %{acc | imported: acc.imported + 1}
          else
            # Add to batch for processing
            batch_item = %{notice_attrs: notice_attrs, offender_attrs: offender_attrs}
            new_batch = [batch_item | acc.batch]

            if length(new_batch) >= @batch_size do
              # Process batch
              flush_batch(%{acc | batch: new_batch}, hse_agency, dry_run)
            else
              %{acc | batch: new_batch}
            end
          end

        {:skip, reason} ->
          %{acc | skipped: acc.skipped + 1, errors: [{get_row_id(row), reason} | acc.errors]}
      end
    end
  end

  defp flush_batch(%{batch: []} = acc, _hse_agency, _dry_run), do: acc

  defp flush_batch(%{batch: batch} = acc, hse_agency, dry_run) do
    if dry_run do
      %{acc | batch: []}
    else
      # Process each item individually with error handling
      results =
        Enum.map(Enum.reverse(batch), fn item ->
          result =
            try do
              create_notice(item.notice_attrs, item.offender_attrs, hse_agency)
            rescue
              e ->
                {:error, item.notice_attrs.regulator_id, "Exception: #{Exception.message(e)}"}
            end

          # Delay between records to avoid connection pool exhaustion
          Process.sleep(@record_delay_ms)
          result
        end)

      # Delay between batches
      Process.sleep(@batch_delay_ms)

      imported = Enum.count(results, fn r -> match?({:ok, :created, _}, r) end)
      updated = Enum.count(results, fn r -> match?({:ok, :updated, _}, r) end)
      skipped = Enum.count(results, fn r -> match?({:ok, :exists, _}, r) end)

      errors =
        results
        |> Enum.filter(fn r -> match?({:error, _, _}, r) end)
        |> Enum.map(fn {:error, id, reason} -> {id, reason} end)

      %{
        acc
        | batch: [],
          imported: acc.imported + imported,
          updated: acc.updated + updated,
          skipped: acc.skipped + skipped,
          errors: acc.errors ++ errors
      }
    end
  end

  defp parse_notice_row(row) do
    regulator_id = get_field(row, "regulator_id")

    if is_nil(regulator_id) or regulator_id == "" do
      {:skip, "Missing regulator_id"}
    else
      notice_attrs = %{
        regulator_id: regulator_id,
        url: get_field(row, "regulator_url"),
        offence_action_date: parse_date(get_field(row, "offence_action_date")),
        offence_action_type: get_field(row, "offence_action_type"),
        compliance_date: parse_date(get_field(row, "offence_compliance_date")),
        notice_body: get_field(row, "offence_description"),
        offence_breaches: get_field(row, "offence_breaches_clean"),
        regulator_function:
          parse_regulator_function(get_field(row, "regulator_regulator_function")),
        notice_status: parse_notice_status(get_field(row, "offence_result"))
      }

      offender_attrs = %{
        name: get_field(row, "offender_name"),
        local_authority: get_field(row, "offender_local_authority"),
        sic_code: get_field(row, "offender_sic"),
        main_activity: get_field(row, "offender_main_activity"),
        industry: get_field(row, "offender_industry"),
        address: get_field(row, "offender_address"),
        country: get_field(row, "offender_country"),
        business_type: get_field(row, "offender_business_type")
      }

      # Validate required fields
      if is_nil(offender_attrs.name) or offender_attrs.name == "" do
        {:skip, "Missing offender_name"}
      else
        {:ok, notice_attrs, offender_attrs}
      end
    end
  end

  defp get_field(row, key) do
    case Map.get(row, key) do
      nil -> nil
      "" -> nil
      value -> String.trim(value)
    end
  end

  defp parse_date(nil), do: nil
  defp parse_date(""), do: nil

  defp parse_date(date_str) do
    case Date.from_iso8601(date_str) do
      {:ok, date} ->
        date

      {:error, _} ->
        # Try DD/MM/YYYY format
        case String.split(date_str, "/") do
          [day, month, year] ->
            with {d, ""} <- Integer.parse(day),
                 {m, ""} <- Integer.parse(month),
                 {y, ""} <- Integer.parse(year),
                 {:ok, date} <- Date.new(y, m, d) do
              date
            else
              _ -> nil
            end

          _ ->
            nil
        end
    end
  end

  defp parse_regulator_function(nil), do: nil
  defp parse_regulator_function(""), do: nil

  defp parse_regulator_function(function) do
    # Strip "HSE_" prefix if present
    function
    |> String.replace_prefix("HSE_", "")
    |> String.trim()
  end

  defp parse_notice_status(nil), do: nil
  defp parse_notice_status(""), do: nil

  defp parse_notice_status(status) do
    normalized = String.downcase(status)

    cond do
      String.contains?(normalized, "in force") -> :in_force
      String.contains?(normalized, "complied") -> :complied
      String.contains?(normalized, "withdrawn") -> :withdrawn
      String.contains?(normalized, "appealed") -> :appealed
      String.contains?(normalized, "cancelled") -> :cancelled
      true -> nil
    end
  end

  defp create_notice(notice_attrs, offender_attrs, hse_agency) do
    require Ash.Query

    # Check if notice already exists
    existing_query =
      Enforcement.Notice
      |> Ash.Query.filter(
        regulator_id == ^notice_attrs.regulator_id and agency_id == ^hse_agency.id
      )

    case Ash.read(existing_query) do
      {:ok, [existing | _]} ->
        # Already exists
        {:ok, :exists, existing.regulator_id}

      {:ok, []} ->
        # Create new notice
        do_create_notice(notice_attrs, offender_attrs, hse_agency)

      {:error, error} ->
        {:error, notice_attrs.regulator_id, inspect(error)}
    end
  end

  defp do_create_notice(notice_attrs, offender_attrs, hse_agency) do
    # Find or create offender
    case Enforcement.Offender.find_or_create_offender(offender_attrs) do
      {:ok, offender} ->
        # Create notice with direct IDs
        full_attrs =
          notice_attrs
          |> Map.put(:agency_id, hse_agency.id)
          |> Map.put(:offender_id, offender.id)
          |> Enum.reject(fn {_k, v} -> is_nil(v) end)
          |> Map.new()

        case Ash.create(Enforcement.Notice, full_attrs) do
          {:ok, notice} ->
            {:ok, :created, notice.regulator_id}

          {:error, error} ->
            {:error, notice_attrs.regulator_id, inspect(error)}
        end

      {:error, error} ->
        {:error, notice_attrs.regulator_id, "Offender error: #{inspect(error)}"}
    end
  end

  defp print_summary(result, duration_sec, dry_run) do
    IO.puts("\n\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")

    if dry_run do
      IO.puts("  DRY RUN Complete (no changes made)")
    else
      IO.puts("  Import Complete!")
    end

    IO.puts("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
    IO.puts("  Created:      #{result.imported}")
    IO.puts("  Updated:      #{result.updated}")
    IO.puts("  Fast-skipped: #{result.fast_skipped} (already in DB)")
    IO.puts("  Skipped:      #{result.skipped} (invalid data)")
    IO.puts("  Errors:       #{length(result.errors)}")
    IO.puts("  Duration:     #{Float.round(duration_sec, 1)}s")
    IO.puts("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")

    if length(result.errors) > 0 and length(result.errors) <= 20 do
      IO.puts("\n  Errors:")

      Enum.each(Enum.take(result.errors, 20), fn {id, reason} ->
        IO.puts("    #{id}: #{reason}")
      end)

      if length(result.errors) > 20 do
        IO.puts("    ... and #{length(result.errors) - 20} more errors")
      end
    end

    IO.puts("")
  end
end

# Parse command line arguments
{opts, args, _} =
  OptionParser.parse(System.argv(),
    strict: [limit: :integer, dry_run: :boolean],
    aliases: [l: :limit, n: :dry_run]
  )

# Get CSV path
csv_path =
  case args do
    [path | _] ->
      Path.expand(path)

    [] ->
      default_path = Path.expand("~/Downloads/⚖️ Regulatory Action -  🇬🇧️ UK_Actions-EXPORT.csv")

      if File.exists?(default_path) do
        default_path
      else
        IO.puts(
          "Usage: mix run #{Path.basename(__ENV__.file)} <csv_path> [--limit N] [--dry-run]"
        )

        IO.puts("\nExamples:")

        IO.puts(
          "  mix run scripts/data/import_hse_notices_from_csv.exs ~/Downloads/UK_Actions-EXPORT.csv"
        )

        IO.puts(
          "  mix run scripts/data/import_hse_notices_from_csv.exs ~/Downloads/UK_Actions-EXPORT.csv --limit 100"
        )

        IO.puts(
          "  mix run scripts/data/import_hse_notices_from_csv.exs ~/Downloads/UK_Actions-EXPORT.csv --dry-run"
        )

        System.halt(1)
      end
  end

# Build options
import_opts = [
  limit: Keyword.get(opts, :limit, :all),
  dry_run: Keyword.get(opts, :dry_run, false)
]

# Run the importer
HseNoticeImporter.run(csv_path, import_opts)
