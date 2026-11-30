defmodule EhsEnforcement.Enforcement.Releases.PublishAction do
  @moduledoc """
  The `:publish` action of the six shared resources (`admin-production-split.md`
  §4.4, step 4): upserts a frozen row exactly as it was drafted, every
  attribute including `id` and the timestamps, with no other changes.

  Only Publish and Rollback call it, inside `Published.with_published/1`, so
  it writes `public`. Added with `fragments: [..., PublishAction]`.
  """
  use Spark.Dsl.Fragment, of: Ash.Resource

  actions do
    create :publish do
      description("Release Publish: upsert a frozen workbench row into public, as is")
      argument(:row, :map, allow_nil?: false)
      upsert?(true)
      upsert_fields(:replace_all)
      change(EhsEnforcement.Enforcement.Releases.Changes.ApplyFrozenRow)
    end
  end
end
