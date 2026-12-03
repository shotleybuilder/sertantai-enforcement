defmodule EhsEnforcement.Enforcement.Releases.Checks.Validity do
  @moduledoc """
  Every frozen upsert is a valid row: each field casts to its Ash type, no
  `allow_nil?: false` field is nil, and the required fields are present
  (agency, offender and the date for cases and notices). Any failure blocks.
  """
  @behaviour EhsEnforcement.Enforcement.Releases.Checks

  alias EhsEnforcement.Enforcement.Releases.{Checks, Draft}

  # At least one field of each group must be present.
  @required %{
    "cases" => [["agency_id"], ["offender_id"], ["offence_action_date"]],
    "notices" => [["agency_id"], ["offender_id"], ["notice_date", "offence_action_date"]],
    "offences" => [["legislation_id"], ["case_id", "notice_id"]]
  }

  @impl true
  def name, do: "validity"

  @impl true
  def run(%{scans: %{"validity" => failures}}) do
    level = if failures == [], do: :pass, else: :block
    {level, %{"failures" => length(failures), "examples" => Checks.sample(failures)}}
  end

  @impl true
  def scan(table, items, _published) do
    attributes = Ash.Resource.Info.attributes(Draft.resource!(table))
    required = Map.get(@required, table, [])

    for item <- items,
        item.op == :upsert,
        problems = problems(item.row, attributes, required),
        problems != [],
        do: %{"table" => table, "row_id" => item.row_id, "problems" => problems}
  end

  defp problems(row, attributes, required) do
    type_problems =
      Enum.flat_map(attributes, fn attribute ->
        name = Atom.to_string(attribute.name)
        value = Map.get(row, name)

        cond do
          is_nil(value) and not attribute.allow_nil? ->
            ["#{name} is nil"]

          is_nil(value) ->
            []

          match?({:ok, _}, Ash.Type.cast_input(attribute.type, value, attribute.constraints)) ->
            []

          true ->
            ["#{name} doesn't cast to #{inspect(attribute.type)}"]
        end
      end)

    missing =
      required
      |> Enum.reject(fn group -> Enum.any?(group, &present?(Map.get(row, &1))) end)
      |> Enum.map(&"#{Enum.join(&1, " or ")} missing")

    type_problems ++ missing
  end

  defp present?(nil), do: false
  defp present?(""), do: false
  defp present?(_value), do: true
end
