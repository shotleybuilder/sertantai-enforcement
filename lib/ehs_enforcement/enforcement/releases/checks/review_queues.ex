defmodule EhsEnforcement.Enforcement.Releases.Checks.ReviewQueues do
  @moduledoc """
  No unfinished `OffenderMatchReview` (pending or needs review) touches the
  batch: an offender in it, or the offender of a case or notice in it. Any
  such review blocks.
  """
  @behaviour EhsEnforcement.Enforcement.Releases.Checks

  require Ash.Query

  alias EhsEnforcement.Enforcement.OffenderMatchReview
  alias EhsEnforcement.Enforcement.Releases.Checks

  @unfinished [:pending, :needs_review]

  @impl true
  def name, do: "review_queues"

  @impl true
  def run(%{by_table: by_table, actor: actor}) do
    offender_ids =
      (Enum.map(by_table["offenders"].upsert, & &1.row_id) ++
         for(
           table <- ["cases", "notices"],
           item <- by_table[table].upsert,
           id = item.row["offender_id"],
           not is_nil(id),
           do: id
         ))
      |> Enum.uniq()

    reviews =
      offender_ids
      |> Enum.chunk_every(5_000)
      |> Enum.flat_map(fn chunk ->
        OffenderMatchReview
        |> Ash.Query.filter(offender_id in ^chunk and status in ^@unfinished)
        |> Ash.read!(actor: actor)
      end)

    level = if reviews == [], do: :pass, else: :block

    {level,
     %{
       "unfinished_reviews" => length(reviews),
       "examples" =>
         reviews
         |> Checks.sample()
         |> Enum.map(&%{"review_id" => &1.id, "offender_id" => &1.offender_id})
     }}
  end
end
