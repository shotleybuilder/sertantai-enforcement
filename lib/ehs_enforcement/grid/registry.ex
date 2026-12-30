defmodule EhsEnforcement.Grid.Registry do
  @moduledoc """
  The grids served at `GET /api/grid/:grid/:kind`, by name (session
  2026-12-28, gridlite for cases and notices).

  - `cases`: the case list's columns, with fines and costs summed by the
    `totals` kind (the cases page's totals strip).
  - `notices`: the notice list's columns. The grid pages through every
    notice, at most `max_page_size` rows a response; `GET /api/notices` and
    its count cap are unchanged. `date` is the notice's one date: FRA and
    SEPA fill only `notice_date`, HSE only `offence_action_date`, and where
    both are set they agree (dev, 2026-12-28).

  - `offenders`: with their totals as computed columns (the Ash
    aggregates), counted over live cases and notices only. Sorted by
    `total_fines`, a page takes about 80 ms in dev (33k offenders; the
    `offender_id` indexes).
  - `offences`: with the Ash calculations `parent_type`, `parent_reference`
    and `severity_category` (its bands), and the legislation's title, as
    computed columns.
  - `legislation`: its stored columns (the totals are stored).

  Cases and notices also serve `legislation_ids`: the ids of the
  legislation their live offences cite, a JSON array of text, so a filter
  `jsonb_has_key <id>` selects the records that cite one law (the
  legislation page's links, `?legislation=`; session 2026-12-30,
  legislation links). It is `unsearched`: its subquery stays out of
  global search.

  Archived rows are left out (`base_where`). Agency and offender go by id;
  the SPA labels them. A computed column's SQL is fixed here, never input,
  and names its outer table (`"offenders"."id"`) where it correlates
  (session 2026-12-28, gridlite for the other tables).
  """

  alias EhsEnforcement.Grid.Spec

  @live "archived_at IS NULL"

  # The legislation a case's (or notice's) live offences cite, by the
  # offences' parent index (`offences_case_id_index`, `offences_notice_id_index`).
  @case_legislation_ids %{
    sql:
      ~s|(SELECT jsonb_agg(DISTINCT o."legislation_id"::text) FROM "offences" o WHERE o."case_id" = "cases"."id" AND o."archived_at" IS NULL AND o."legislation_id" IS NOT NULL)|,
    type: "jsonb"
  }
  @notice_legislation_ids %{
    sql:
      ~s|(SELECT jsonb_agg(DISTINCT o."legislation_id"::text) FROM "offences" o WHERE o."notice_id" = "notices"."id" AND o."archived_at" IS NULL AND o."legislation_id" IS NOT NULL)|,
    type: "jsonb"
  }

  @cases %Spec{
    name: "cases",
    table: "cases",
    columns: ~w(id case_reference regulator_id offence_action_date offence_hearing_date
                offence_result offence_action_type offence_fine offence_costs
                offence_breaches agency_id offender_id url legislation_ids),
    computed: %{"legislation_ids" => @case_legislation_ids},
    unsearched: ~w(legislation_ids),
    totals: ~w(offence_fine offence_costs),
    max_page_size: 500,
    base_where: @live
  }

  @notices %Spec{
    name: "notices",
    table: "notices",
    columns: ~w(id regulator_id date notice_date operative_date compliance_date
                offence_action_date offence_action_type offence_breaches
                environmental_impact notice_status agency_id offender_id url legislation_ids),
    computed: %{
      "date" => %{sql: ~s|COALESCE("notice_date", "offence_action_date")|, type: "date"},
      "legislation_ids" => @notice_legislation_ids
    },
    unsearched: ~w(legislation_ids),
    max_page_size: 500,
    base_where: @live
  }

  @offenders %Spec{
    name: "offenders",
    table: "offenders",
    columns: ~w(id name company_registration_number business_type local_authority industry
                town county postcode first_seen_date last_seen_date
                total_cases total_notices total_fines),
    computed: %{
      "total_cases" => %{
        sql:
          ~s|SELECT COUNT(*) FROM "cases" c WHERE c."offender_id" = "offenders"."id" AND c."archived_at" IS NULL|,
        type: "bigint"
      },
      "total_notices" => %{
        sql:
          ~s|SELECT COUNT(*) FROM "notices" n WHERE n."offender_id" = "offenders"."id" AND n."archived_at" IS NULL|,
        type: "bigint"
      },
      "total_fines" => %{
        sql:
          ~s|SELECT COALESCE(SUM(c."offence_fine"), 0) FROM "cases" c WHERE c."offender_id" = "offenders"."id" AND c."archived_at" IS NULL|,
        type: "numeric"
      }
    },
    max_page_size: 500,
    base_where: @live
  }

  @offences %Spec{
    name: "offences",
    table: "offences",
    columns: ~w(id offence_description offence_reference legislation_title legislation_part
                parent_type parent_reference fine severity_category sequence_number created_at
                legislation_id case_id notice_id),
    computed: %{
      "parent_type" => %{
        sql:
          ~s|CASE WHEN "offences"."case_id" IS NOT NULL THEN 'Case' WHEN "offences"."notice_id" IS NOT NULL THEN 'Notice' END|,
        type: "text"
      },
      "parent_reference" => %{
        sql:
          ~s|CASE WHEN "offences"."case_id" IS NOT NULL THEN (SELECT c."case_reference" FROM "cases" c WHERE c."id" = "offences"."case_id") WHEN "offences"."notice_id" IS NOT NULL THEN (SELECT n."regulator_ref_number" FROM "notices" n WHERE n."id" = "offences"."notice_id") END|,
        type: "text"
      },
      "severity_category" => %{
        sql:
          ~s|CASE WHEN "offences"."fine" IS NULL OR "offences"."fine" = 0 THEN 'None' WHEN "offences"."fine" < 1000 THEN 'Low' WHEN "offences"."fine" < 10000 THEN 'Medium' ELSE 'High' END|,
        type: "text"
      },
      "legislation_title" => %{
        sql:
          ~s|SELECT l."legislation_title" FROM "legislation" l WHERE l."id" = "offences"."legislation_id"|,
        type: "text"
      }
    },
    max_page_size: 500,
    base_where: @live
  }

  @legislation %Spec{
    name: "legislation",
    table: "legislation",
    columns: ~w(id legislation_title legislation_year legislation_number legislation_type
                total_offences total_cases total_notices first_used_date last_used_date
                legislation_url),
    max_page_size: 500,
    base_where: @live
  }

  @grids [@cases, @notices, @offenders, @offences, @legislation]

  @spec fetch(String.t()) :: {:ok, Spec.t()} | :error
  def fetch(name) do
    case Enum.find(@grids, &(&1.name == name)) do
      nil -> :error
      spec -> {:ok, spec}
    end
  end
end
