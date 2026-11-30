defmodule EhsEnforcement.Enforcement.Releases.Checks.Ai do
  @moduledoc """
  AI output in the batch has been validated: each enrichment of a case or
  notice in the batch has an `EnrichmentValidation` rated 3 or more. An
  enrichment without one warns.
  """
  @behaviour EhsEnforcement.Enforcement.Releases.Checks

  require Ash.Query

  alias EhsEnforcement.Enforcement.{Enrichment, EnrichmentValidation}
  alias EhsEnforcement.Enforcement.Releases.Checks

  @passing_rating 3

  @impl true
  def name, do: "ai"

  @impl true
  def run(%{by_table: by_table, actor: actor}) do
    case_ids = Enum.map(by_table["cases"].upsert, & &1.row_id)
    notice_ids = Enum.map(by_table["notices"].upsert, & &1.row_id)

    enrichments =
      chunked(case_ids, fn chunk ->
        Enrichment |> Ash.Query.filter(case_id in ^chunk) |> Ash.read!(actor: actor)
      end) ++
        chunked(notice_ids, fn chunk ->
          Enrichment |> Ash.Query.filter(notice_id in ^chunk) |> Ash.read!(actor: actor)
        end)

    validated =
      enrichments
      |> Enum.map(& &1.id)
      |> chunked(fn chunk ->
        EnrichmentValidation
        |> Ash.Query.filter(enrichment_id in ^chunk and rating >= @passing_rating)
        |> Ash.read!(actor: actor)
      end)
      |> MapSet.new(& &1.enrichment_id)

    unvalidated = Enum.reject(enrichments, &MapSet.member?(validated, &1.id))

    level = if unvalidated == [], do: :pass, else: :warn

    {level,
     %{
       "enrichments" => length(enrichments),
       "unvalidated" => length(unvalidated),
       "examples" =>
         unvalidated
         |> Checks.sample()
         |> Enum.map(
           &%{"enrichment_id" => &1.id, "case_id" => &1.case_id, "notice_id" => &1.notice_id}
         )
     }}
  end

  defp chunked([], _fun), do: []
  defp chunked(ids, fun), do: ids |> Enum.chunk_every(5_000) |> Enum.flat_map(fun)
end
