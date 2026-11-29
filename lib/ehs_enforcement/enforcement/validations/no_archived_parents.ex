defmodule EhsEnforcement.Enforcement.Validations.NoArchivedParents do
  @moduledoc """
  Refuses to unarchive a record while one of its parents is archived, so a
  restored row never points at a hidden parent (Decision 1 of session
  `2026-11-29-admin-split-archival`).

      validate {NoArchivedParents, parents: [{Agency, :agency_id}, {Offender, :offender_id}]}

  A nil foreign key is skipped. A parent counts as archived when its default
  read (which hides archived rows) can't find it.
  """
  use Ash.Resource.Validation

  require Ash.Query

  @impl true
  def init(opts) do
    case Keyword.fetch(opts, :parents) do
      {:ok, parents} when is_list(parents) -> {:ok, opts}
      _ -> {:error, "parents must be a list of {resource, foreign_key}"}
    end
  end

  @impl true
  def validate(changeset, opts, _context) do
    opts[:parents]
    |> Enum.filter(fn {resource, fk} -> archived?(resource, Map.get(changeset.data, fk)) end)
    |> case do
      [] ->
        :ok

      archived ->
        names =
          Enum.map_join(archived, " and ", fn {r, _} -> r |> Module.split() |> List.last() end)

        {:error,
         field: :id, message: "cannot unarchive: its #{names} is archived; unarchive that first"}
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  defp archived?(_resource, nil), do: false

  # An integrity check: it must see the parent whoever is unarchiving, so it
  # skips authorisation (one of the two such calls in lib; session
  # 2026-11-29-admin-split-actor-sweep)
  defp archived?(resource, id) do
    not (resource
         |> Ash.Query.filter(id == ^id)
         |> Ash.exists?(authorize?: false))
  end
end
