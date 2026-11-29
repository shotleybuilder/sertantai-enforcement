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
    |> Ash.Changeset.force_change_attribute(:reviewed_by_login, login(context.actor))
  end

  defp login(%Actor{role: :admin, login: login}), do: login
  defp login(_other), do: nil
end
