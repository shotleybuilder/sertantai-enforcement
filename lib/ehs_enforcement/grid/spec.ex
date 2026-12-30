defmodule EhsEnforcement.Grid.Spec do
  @moduledoc """
  One table served over GridLite's HTTP protocol (svelte-gridlite-kit#70).

  - `table`: the table, a plain identifier, unqualified: the image's role
    `search_path` picks the schema (the tenant `public`, the admin
    `workbench`; `admin-production-split.md` §4.3).
  - `columns`: the served columns, in order: the allowlist. Nothing else in
    the table is read or sent.
  - `max_page_size`: the page cap (`introspect.maxPageSize`), or nil.
  - `collation`: a collation for ordering and comparing text columns, or nil
    for the database's. The conformance table uses `"C"`, as PGLite does.
  - `base_where`: fixed SQL ANDed into every query (no user input), or nil.
    The served tables use it to leave out archived rows (`archived_at IS
    NULL`), which raw SQL doesn't do by itself.
  - `computed`: columns that are fixed SQL expressions, by name:
    `%{sql: "COALESCE(a, b)", type: "date"}` (a Postgres type name). They
    go in `columns` like any other; the expression is never user input.
  - `totals`: number columns the `totals` kind sums (enforcement's kind,
    not the protocol's), or `[]` for the count alone.
  - `unsearched`: columns global search leaves out when the descriptor
    names no `searchColumns` (the SPA sends none): a computed column whose
    subquery would otherwise run for every row of every search, such as
    cases' `legislation_ids`. They still filter and sort.
  - `data_version`: `:release` (the published release, `Api.ReleaseTag`) or
    a fixed string (tests). It is part of every ETag.
  """

  @enforce_keys [:name, :table, :columns]
  defstruct [
    :name,
    :table,
    :columns,
    max_page_size: nil,
    collation: nil,
    base_where: nil,
    computed: %{},
    totals: [],
    unsearched: [],
    data_version: :release
  ]

  @type t :: %__MODULE__{
          name: String.t(),
          table: String.t(),
          columns: [String.t()],
          max_page_size: pos_integer() | nil,
          collation: String.t() | nil,
          base_where: String.t() | nil,
          computed: %{optional(String.t()) => %{sql: String.t(), type: String.t()}},
          totals: [String.t()],
          unsearched: [String.t()],
          data_version: :release | String.t()
        }
end
