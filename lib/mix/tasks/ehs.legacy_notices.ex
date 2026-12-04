defmodule Mix.Tasks.Ehs.LegacyNotices do
  @shortdoc "Merge the legacy prod DB's missing notices into the working copy"
  @moduledoc """
  Reads the notices and offenders from a legacy prod dump (`pg_restore -Fc`
  format) and merges the notices the working copy lacks, through
  `EhsEnforcement.Maintenance.LegacyNotices` (session 2026-12-04, legacy notice
  merge). A dry run by default: it prints the counts and writes nothing.

  Usage:
    mix ehs.legacy_notices --dump PATH [--report PATH] [--write]

  Options:
    --dump PATH     The legacy dump (needs `pg_restore` on the PATH)
    --report PATH   Write the conflicts (rows both have, with different fields) as TSV
    --write         Create the new notices (writes to the database)
  """

  use Mix.Task

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Enforcement.Offender
  alias EhsEnforcement.Maintenance.LegacyNotices

  @agencies %{
    "e6bfd4d4-22a8-496d-84a2-ebbf330df0cb" => "hse",
    "8f144829-a91c-4dc2-812f-040265d4cc17" => "ea"
  }

  @impl Mix.Task
  def run(args) do
    {opts, _} =
      OptionParser.parse!(args, strict: [dump: :string, report: :string, write: :boolean])

    dump = opts[:dump] || Mix.raise("Pass --dump PATH")
    Mix.Task.run("app.start")

    actor = Actor.system("mix:legacy_notices")
    notices = LegacyNotices.read_copy(restore(dump, "notices"))
    classes = LegacyNotices.classify(notices, LegacyNotices.dev_keys(actor))
    dev_offenders = dev_offender_ids(actor)
    missing = LegacyNotices.missing_offenders(classes.new, dev_offenders)

    info("new", by_agency(classes.new))
    info("junk", by_agency(classes.junk))
    info("in dev", by_agency(classes.in_dev))
    info("conflicts", by_agency(Enum.map(classes.conflicts, &elem(&1, 0))))
    Mix.shell().info("offenders to resolve: #{length(missing)}")

    if opts[:report], do: write_report(opts[:report], classes.conflicts)
    if opts[:write], do: write(classes.new, dump, dev_offenders, actor)
  end

  defp write(rows, dump, dev_offenders, actor) do
    legacy_offenders =
      dump |> restore("offenders") |> LegacyNotices.read_copy() |> Map.new(&{&1["id"], &1})

    case LegacyNotices.create(rows, legacy_offenders, dev_offenders, actor) do
      {:ok, counts} -> Mix.shell().info("created: #{inspect(counts)}")
      {:error, reason} -> Mix.raise("stopped: #{inspect(reason)}")
    end
  end

  defp restore(dump, table) do
    case System.cmd("pg_restore", ["-f", "-", "-a", "-t", table, dump]) do
      {text, 0} -> text
      {_, status} -> Mix.raise("pg_restore -t #{table} exited #{status}")
    end
  end

  defp dev_offender_ids(actor) do
    Offender
    |> Ash.Query.for_read(:read, %{}, actor: actor)
    |> Ash.Query.select([:id])
    |> Ash.read!()
    |> MapSet.new(& &1.id)
  end

  defp by_agency(rows), do: Enum.frequencies_by(rows, &Map.get(@agencies, &1["agency_id"], "?"))

  defp info(label, counts), do: Mix.shell().info("#{label}: #{inspect(counts)}")

  defp write_report(path, conflicts) do
    lines =
      Enum.map(conflicts, fn {row, dev} ->
        diffs =
          for {field, dev_value} <- Enum.sort(dev),
              row[field] != dev_value,
              do: "#{field}: #{row[field]} | #{dev_value}"

        Enum.join([@agencies[row["agency_id"]], row["regulator_id"] | diffs], "\t")
      end)

    File.write!(
      path,
      Enum.join(["agency\tregulator_id\tfield: legacy | dev" | lines], "\n") <> "\n"
    )

    Mix.shell().info("report: #{path} (#{length(lines)} rows)")
  end
end
