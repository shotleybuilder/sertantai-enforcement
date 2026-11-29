defmodule EhsEnforcement.Enforcement.Validations.NoLiveChildren do
  @moduledoc """
  Refuses to destroy (archive) a record while live children still reference it.

  With `ash_archival` a destroy only sets `archived_at`, so the foreign keys
  (all `NO ACTION`) no longer stop a parent being deleted under its children.
  This keeps today's behaviour: the delete is refused, and no live row ever
  points at a hidden parent (admin-production-split.md §4.4, Decision 1 of
  session `2026-11-29-admin-split-archival`). A parent whose children are all
  archived can be archived.

      validate {NoLiveChildren, children: [{Case, :agency_id}, {Notice, :agency_id}]},
        on: [:destroy]

  A child resource with archival counts only its live rows (its default read
  hides archived ones); one without (`Enrichment`, `OffenderMatchReview`)
  counts every row.
  """
  use Ash.Resource.Validation

  require Ash.Query

  @impl true
  def init(opts) do
    case Keyword.fetch(opts, :children) do
      {:ok, children} when is_list(children) -> {:ok, opts}
      _ -> {:error, "children must be a list of {resource, foreign_key}"}
    end
  end

  @impl true
  def validate(changeset, opts, _context) do
    id = changeset.data.id

    opts[:children]
    |> Enum.map(fn {resource, fk} -> {resource, live_children(resource, fk, id)} end)
    |> Enum.reject(fn {_resource, count} -> count == 0 end)
    |> case do
      [] ->
        :ok

      found ->
        {:error,
         field: :id,
         message:
           "cannot delete: #{describe_found(found)} still reference it; delete or move them first"}
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  # A record not yet saved (nil id) has no children
  defp live_children(_resource, _fk, nil), do: 0

  # An integrity check: it must count every live child, whoever is deleting,
  # so it skips authorisation (one of the two such calls in lib; session
  # 2026-11-29-admin-split-actor-sweep)
  defp live_children(resource, fk, id) do
    resource
    |> Ash.Query.filter(^Ash.Expr.ref(fk) == ^id)
    |> Ash.count!(authorize?: false)
  end

  defp describe_found(found) do
    Enum.map_join(found, " and ", fn {resource, count} ->
      "#{count} live #{resource |> Module.split() |> List.last()} record(s)"
    end)
  end
end
