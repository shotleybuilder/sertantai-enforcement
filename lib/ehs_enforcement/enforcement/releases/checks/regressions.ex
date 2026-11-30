defmodule EhsEnforcement.Enforcement.Releases.Checks.Regressions do
  @moduledoc """
  Each changed row (an upsert of a row already published) is diffed against
  its published copy. A change to a field on the list warns; any other field
  change (enrichment, URLs, matching metadata, `updated_at`) passes.

  The list is part of the check set: changing it bumps `Checks.version/0`.
  """
  @behaviour EhsEnforcement.Enforcement.Releases.Checks

  alias EhsEnforcement.Enforcement.Releases.{Checks, Frozen}

  # The regulator's reference or id, the agency, the offender, the offence or
  # decision dates, the amounts, the notice type or outcome, the legislation link.
  @watched %{
    "agencies" => ~w(code name),
    "offenders" => ~w(name company_registration_number),
    "legislation" => ~w(legislation_title legislation_year legislation_number legislation_type),
    "cases" =>
      ~w(case_reference regulator_id agency_id offender_id offence_action_date offence_hearing_date offence_fine offence_costs offence_result),
    "notices" =>
      ~w(regulator_id regulator_ref_number agency_id offender_id notice_date operative_date compliance_date offence_action_date offence_action_type notice_status penalty_amount),
    "offences" => ~w(offence_reference case_id notice_id legislation_id fine)
  }

  @doc "The watched fields per table."
  def watched, do: @watched

  @impl true
  def name, do: "regressions"

  @impl true
  def run(%{by_table: by_table, published: published}) do
    changes =
      Enum.flat_map(by_table, fn {table, %{upsert: upserts}} ->
        live = Map.fetch!(published, table)
        fields = Map.fetch!(@watched, table)

        for item <- upserts,
            record = live[item.row_id],
            not is_nil(record),
            before = Frozen.freeze(record),
            changed = Enum.filter(fields, &(before[&1] != item.row[&1])),
            changed != [],
            do: %{"table" => table, "row_id" => item.row_id, "fields" => changed}
      end)

    level = if changes == [], do: :pass, else: :warn

    {level,
     %{
       "changed_rows" => length(changes),
       "per_table" => Enum.frequencies_by(changes, & &1["table"]),
       "examples" => Checks.sample(changes)
     }}
  end
end
