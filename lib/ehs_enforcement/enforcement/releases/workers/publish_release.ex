defmodule EhsEnforcement.Enforcement.Releases.Workers.PublishRelease do
  @moduledoc """
  Publishes an approved release (`Releases.publish/2`). Enqueued by approval,
  automatic or by a person. One attempt: a failure leaves the release
  `failed`, and the next draft starts again from the last published watermark.
  """
  use Oban.Worker,
    queue: :releases,
    max_attempts: 1,
    unique: [period: :infinity, keys: [:release_id], states: [:available, :scheduled, :executing]]

  alias EhsEnforcement.Admin.Actor
  alias EhsEnforcement.Enforcement.Releases
  alias EhsEnforcement.Enforcement.Releases.Release

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"release_id" => id}}) do
    actor = Actor.system("oban:release")

    with {:ok, release} <- Ash.get(Release, id, actor: actor),
         {:ok, _published} <- Releases.publish(release, actor) do
      :ok
    end
  end
end
