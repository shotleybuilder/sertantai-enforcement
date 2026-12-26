defmodule EhsEnforcement.Enforcement.Releases.Changes.VerifyItemsHash do
  @moduledoc """
  Before a release is approved, re-hashes every item from its frozen row and
  recomputes the release's `items_hash`. Any mismatch refuses the approval, so
  it applies only to the exact batch that was checked (§4.4, step 3).
  """
  use Ash.Resource.Change

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Enforcement.Releases

  @impl true
  def change(changeset, _opts, context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      case Releases.verify_hash(changeset.data, Actor.of(changeset, context)) do
        :ok ->
          changeset

        {:error, reason} ->
          Ash.Changeset.add_error(changeset, field: :items_hash, message: reason)
      end
    end)
  end
end

defmodule EhsEnforcement.Enforcement.Releases.Changes.Decide do
  @moduledoc "Records a person's decision on a release: the status, who and when."
  use Ash.Resource.Change

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Enforcement.Releases

  @impl true
  def change(changeset, opts, context) do
    {by, at} =
      case Keyword.fetch!(opts, :status) do
        :approved -> {:approved_by_login, :approved_at}
        :rejected -> {:rejected_by_login, :rejected_at}
      end

    changeset
    |> Ash.Changeset.force_change_attribute(:status, Keyword.fetch!(opts, :status))
    |> Ash.Changeset.force_change_attribute(at, DateTime.utc_now())
    |> set_login_at_run_time(by, context)
  end

  @doc """
  Sets `field` to the acting person's login when the action runs, from the
  run-time actor (`Actor.of/2`), even when the changeset was built without one
  (#29).
  """
  @spec set_login_at_run_time(Ash.Changeset.t(), atom(), Ash.Resource.Change.Context.t()) ::
          Ash.Changeset.t()
  def set_login_at_run_time(changeset, field, context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      Ash.Changeset.force_change_attribute(
        changeset,
        field,
        Releases.actor_login(Actor.of(changeset, context))
      )
    end)
  end
end

defmodule EhsEnforcement.Enforcement.Releases.Changes.SetClearedBy do
  @moduledoc "Records who cleared a hold."
  use Ash.Resource.Change

  alias EhsEnforcement.Enforcement.Releases.Changes.Decide

  @impl true
  def change(changeset, _opts, context) do
    Decide.set_login_at_run_time(changeset, :cleared_by_login, context)
  end
end

defmodule EhsEnforcement.Enforcement.Releases.Validations.StatusWas do
  @moduledoc """
  The record's status before the action is the given one (or one of them).
  Unlike `attribute_equals/2`, which sees the changed value, this checks the
  stored one: `validate {StatusWas, status: :checking}`.
  """
  use Ash.Resource.Validation

  @impl true
  def validate(changeset, opts, _context) do
    allowed = opts |> Keyword.fetch!(:status) |> List.wrap()
    status = changeset.data.status

    if status in allowed do
      :ok
    else
      {:error,
       field: :status, message: "is #{status}; the action needs #{Enum.join(allowed, " or ")}"}
    end
  end
end

defmodule EhsEnforcement.Enforcement.Releases.Changes.ApplyFrozenRow do
  @moduledoc """
  Sets every attribute from the `row` argument, a frozen JSON copy of the row
  (`Releases.Frozen.freeze/1`). Each value is cast to its attribute's type, so
  the published row matches the workbench row it was frozen from.
  """
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    row = Ash.Changeset.get_argument(changeset, :row)

    values =
      changeset.resource
      |> Ash.Resource.Info.attributes()
      |> Enum.flat_map(fn %{name: name} ->
        case Map.fetch(row, Atom.to_string(name)) do
          {:ok, value} -> [{name, value}]
          :error -> []
        end
      end)
      |> Map.new()

    Ash.Changeset.force_change_attributes(changeset, values)
  end
end

defmodule EhsEnforcement.Enforcement.Releases.Changes.SetRolledBackBy do
  @moduledoc "Records who rolled a release back."
  use Ash.Resource.Change

  alias EhsEnforcement.Enforcement.Releases.Changes.Decide

  @impl true
  def change(changeset, _opts, context) do
    Decide.set_login_at_run_time(changeset, :rolled_back_by_login, context)
  end
end
