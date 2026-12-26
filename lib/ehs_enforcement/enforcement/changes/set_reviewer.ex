defmodule EhsEnforcement.Enforcement.Changes.SetReviewer do
  @moduledoc """
  Sets an offender match review's outcome, when it was reviewed and who by:
  `reviewed_by_login` is the acting admin's GitHub login (session
  2026-11-29-admin-split-policies). With no admin actor it stays nil.

      change {SetReviewer, status: :approved}
  """
  use Ash.Resource.Change

  alias EhsEnforcement.Admin.Actor

  @impl true
  def change(changeset, opts, context) do
    changeset
    |> Ash.Changeset.force_change_attribute(:status, Keyword.fetch!(opts, :status))
    |> Ash.Changeset.force_change_attribute(:reviewed_at, DateTime.utc_now())
    # Set when the action runs, so it's the run-time actor even when the
    # changeset was built without one (#29)
    |> Ash.Changeset.before_action(fn changeset ->
      Ash.Changeset.force_change_attribute(
        changeset,
        :reviewed_by_login,
        login(Actor.of(changeset, context))
      )
    end)
  end

  defp login(%Actor{role: :admin, login: login}), do: login
  defp login(_other), do: nil
end
