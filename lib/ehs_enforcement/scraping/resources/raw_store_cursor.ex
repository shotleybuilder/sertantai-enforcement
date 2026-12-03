defmodule EhsEnforcement.Scraping.RawStoreCursor do
  @moduledoc """
  How far a raw-store loader has read its store's `index.jsonl`: a byte
  offset, one row per store (`name`, e.g. "hse"). The store is mounted
  read-only, so the cursor lives here (`Scraping.Hse.RawLoader`; session
  2026-12-03-hse-raw-load). Admin-only data: the tenant never reads it.
  """

  use Ash.Resource,
    fragments: [EhsEnforcement.Admin.Policies],
    domain: EhsEnforcement.Scraping,
    data_layer: AshPostgres.DataLayer

  postgres do
    table("raw_store_cursors")
    repo(EhsEnforcement.Repo)
  end

  attributes do
    uuid_primary_key(:id)

    attribute :name, :string do
      allow_nil?(false)
      public?(true)
    end

    attribute :byte_offset, :integer do
      allow_nil?(false)
      default(0)
      constraints(min: 0)
      public?(true)
    end

    # Lines read since the last reset, and the `ts` of the last one
    attribute :lines_read, :integer do
      allow_nil?(false)
      default(0)
      public?(true)
    end

    attribute(:last_line_ts, :string, public?: true)

    timestamps()
  end

  identities do
    identity(:unique_name, [:name])
  end

  actions do
    defaults([:read])

    create :advance do
      description("Move a store's cursor (created on first use).")
      accept([:name, :byte_offset, :lines_read, :last_line_ts])
      upsert?(true)
      upsert_identity(:unique_name)
      upsert_fields([:byte_offset, :lines_read, :last_line_ts, :updated_at])
    end

    update :reset do
      description("Back to the start of the index: the next load re-reads every line.")
      accept([])
      change(set_attribute(:byte_offset, 0))
      change(set_attribute(:lines_read, 0))
      change(set_attribute(:last_line_ts, nil))
    end
  end
end
