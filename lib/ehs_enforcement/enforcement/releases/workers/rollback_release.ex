defmodule EhsEnforcement.Enforcement.Releases.Workers.RollbackRelease do
  @moduledoc """
  Rolls back the newest published release (`Releases.rollback/2`), as the
  person who asked for it (`Releases.request_rollback/2`): rollback is a
  person's decision, so the job acts as that admin, not as a system actor.
  """
  use Oban.Worker,
    queue: :releases,
    max_attempts: 1,
    unique: [period: :infinity, keys: [:release_id], states: [:available, :scheduled, :executing]]

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.Release

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"release_id" => id, "login" => login}}) do
    actor = Actor.admin(login)

    with {:ok, release} <- Ash.get(Release, id, actor: actor),
         {:ok, _rolled_back} <- Releases.rollback(release, actor) do
      :ok
    end
  end
end
