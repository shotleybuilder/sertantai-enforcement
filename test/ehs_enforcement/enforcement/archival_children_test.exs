defmodule EhsEnforcement.Enforcement.ArchivalChildrenTest do
  @moduledoc """
  Decision 1 (session 2026-11-29-admin-split-archival): a parent with live
  children can't be archived, as the NO ACTION foreign keys refused before; and
  an archived parent must be unarchived before its child.
  """
  use EhsEnforcement.DataCase, async: false

  import EhsEnforcement.ArchivalFixtures

  alias EhsEnforcement.Enforcement

  alias EhsEnforcement.Enforcement.{
    Agency,
    Case,
    Legislation,
    Offence,
    Offender
  }

  defp refused(record, child) do
    assert {:error, %Ash.Error.Invalid{} = error} =
             Ash.destroy(record, actor: EhsEnforcement.Admin.Actor.system("test"))

    assert Exception.message(error) =~ "live #{child} record(s) still reference it"
  end

  describe "destroy refuses a parent with live children" do
    test "an agency with a case or a notice" do
      a1 = agency(:hse)
      case_for(a1, offender())
      refused(a1, "Case")

      a2 = agency(:ea)
      notice_for(a2, offender("Notice Only Ltd"))
      refused(a2, "Notice")
    end

    test "an offender with a case, a notice or a match review" do
      o1 = offender("With Case Ltd")
      case_for(agency(:hse), o1)
      refused(o1, "Case")

      o2 = offender("With Notice Ltd")
      notice_for(agency(:ea), o2)
      refused(o2, "Notice")

      o3 = offender("With Review Ltd")

      {:ok, _} =
        Enforcement.create_review(
          %{
            offender_id: o3.id,
            searched_at: DateTime.utc_now(),
            confidence_score: 0.5,
            candidate_companies: []
          },
          actor: test_actor()
        )

      refused(o3, "OffenderMatchReview")
    end

    test "a case or a notice with an offence or an enrichment" do
      agency = agency()
      offender = offender()
      leg = legislation()

      c1 = case_for(agency, offender, "C-OFF")
      offence_for(%{case_id: c1.id}, leg)
      refused(c1, "Offence")

      n1 = notice_for(agency, offender, "N-OFF")
      offence_for(%{notice_id: n1.id}, leg, 2)
      refused(n1, "Offence")

      c2 = case_for(agency, offender, "C-ENR")

      {:ok, _} =
        Enforcement.create_enrichment(
          %{
            case_id: c2.id,
            layperson_summary: "x",
            model_version: "m"
          },
          actor: test_actor()
        )

      refused(c2, "Enrichment")
    end

    test "legislation with an offence" do
      leg = legislation()
      offence_for(%{case_id: case_for(agency(), offender()).id}, leg)
      refused(leg, "Offence")
    end
  end

  test "destroy allows a parent whose children are all archived" do
    agency = agency()
    offender = offender()
    leg = legislation()
    case_record = case_for(agency, offender)
    offence = offence_for(%{case_id: case_record.id}, leg)

    archive!(offence)
    archive!(case_record)
    archive!(leg)
    archive!(offender)
    archive!(agency)

    assert read_archived(Agency, agency.id).archived_at
    assert read_archived(Offender, offender.id).archived_at
  end

  describe "unarchive refuses while a parent is archived" do
    test "a case under an archived agency" do
      agency = agency()
      case_record = case_for(agency, offender())
      archive!(case_record)
      archive!(agency)

      assert {:error, error} = unarchive(Case, case_record.id)
      assert Exception.message(error) =~ "its Agency is archived"

      assert {:ok, _} = unarchive(Agency, agency.id)
      assert {:ok, _} = unarchive(Case, case_record.id)
    end

    test "an offence under archived legislation" do
      leg = legislation()
      offence = offence_for(%{case_id: case_for(agency(), offender()).id}, leg)
      archive!(offence)
      archive!(leg)

      assert {:error, error} = unarchive(Offence, offence.id)
      assert Exception.message(error) =~ "its Legislation is archived"
    end
  end

  describe "unarchive fails when a live row holds the identity" do
    test "offender" do
      old = offender("Same Name Ltd")
      archive!(old)
      _new = offender("Same Name Ltd")

      assert {:error, _} = unarchive(Offender, old.id)
    end

    test "legislation" do
      old = legislation("Same Title Act", 2010)
      archive!(old)
      _new = legislation("Same Title Act", 2010)

      assert {:error, _} = unarchive(Legislation, old.id)
    end
  end
end
