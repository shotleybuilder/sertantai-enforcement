defmodule EhsEnforcement.Grid.Registry do
  @moduledoc """
  The grids served at `GET /api/grid/:grid/:kind`, by name (session
  2026-12-28, gridlite for cases and notices).

  - `cases`: the case list's columns.
  - `notices`: the notice list's columns. The grid pages through every
    notice, at most `max_page_size` rows a response; `GET /api/notices` and
    its count cap are unchanged. `date` is the notice's one date: FRA and
    SEPA fill only `notice_date`, HSE only `offence_action_date`, and where
    both are set they agree (dev, 2026-12-28).

  Archived rows are left out (`base_where`). Agency and offender go by id;
  the SPA labels them.
  """

  alias EhsEnforcement.Grid.Spec

  @live "archived_at IS NULL"

  @cases %Spec{
    name: "cases",
    table: "cases",
    columns: ~w(id case_reference regulator_id offence_action_date offence_hearing_date
                offence_result offence_action_type offence_fine offence_costs
                offence_breaches agency_id offender_id url),
    max_page_size: 500,
    base_where: @live
  }

  @notices %Spec{
    name: "notices",
    table: "notices",
    columns: ~w(id regulator_id date notice_date operative_date compliance_date
                offence_action_date offence_action_type offence_breaches
                environmental_impact notice_status agency_id offender_id url),
    computed: %{
      "date" => %{sql: ~s|COALESCE("notice_date", "offence_action_date")|, type: "date"}
    },
    max_page_size: 500,
    base_where: @live
  }

  @spec fetch(String.t()) :: {:ok, Spec.t()} | :error
  def fetch(name) do
    case Enum.find([@cases, @notices], &(&1.name == name)) do
      nil -> :error
      spec -> {:ok, spec}
    end
  end
end
