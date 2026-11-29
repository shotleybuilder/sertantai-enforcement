defmodule EhsEnforcement.Enforcement.EnrichmentValidationTest do
  use EhsEnforcement.DataCase, async: true

  require Ash.Query

  alias EhsEnforcement.Enforcement

  setup do
    # The validator, by GitHub login (step 4b: no local users table)
    unique_id = System.unique_integer([:positive])
    user = %{login: "testvalidator#{unique_id}"}

    # Create test agency, offender, and case
    {:ok, agency} =
      Enforcement.create_agency(
        %{
          code: :hse,
          name: "Health and Safety Executive"
        },
        actor: test_actor()
      )

    {:ok, offender} =
      Enforcement.create_offender(
        %{
          name: "Test Company Ltd",
          local_authority: "Manchester"
        },
        actor: test_actor()
      )

    {:ok, test_case} =
      Enforcement.create_case(
        %{
          agency_id: agency.id,
          offender_id: offender.id,
          regulator_id: "HSE001",
          offence_result: "Guilty",
          offence_fine: Decimal.new("10000.00"),
          offence_action_date: ~D[2024-01-15],
          offence_breaches: "Health and Safety at Work etc. Act 1974"
        },
        actor: test_actor()
      )

    # Create test enrichment
    {:ok, enrichment} =
      Enforcement.create_enrichment(
        %{
          case_id: test_case.id,
          regulation_links: [
            %{"act" => "HSE Act 1974", "section" => "Section 2", "relevance_score" => 0.95}
          ],
          benchmark_analysis: %{"average_fine" => 15000},
          layperson_summary: "Test summary",
          professional_summary: "Professional summary",
          model_version: "gpt-4-turbo"
        },
        actor: test_actor()
      )

    %{
      user: user,
      agency: agency,
      offender: offender,
      test_case: test_case,
      enrichment: enrichment
    }
  end

  describe "enrichment_validation resource - creation" do
    test "creates validation with all fields", %{enrichment: enrichment, user: user} do
      attrs = %{
        enrichment_id: enrichment.id,
        validated_by_login: user.login,
        section: :regulation_links,
        rating: 5,
        corrections: "All regulation references are accurate and comprehensive",
        validation_notes: "Verified against official legislation database"
      }

      assert {:ok, validation} = Enforcement.create_validation(attrs, actor: test_actor())

      assert validation.enrichment_id == enrichment.id
      assert validation.validated_by_login == user.login
      assert validation.section == :regulation_links
      assert validation.rating == 5
      assert validation.corrections =~ "accurate"
      assert validation.validation_notes =~ "official legislation"
      assert validation.validated_at != nil
    end

    test "creates minimal validation", %{enrichment: enrichment, user: user} do
      attrs = %{
        enrichment_id: enrichment.id,
        validated_by_login: user.login,
        section: :benchmark_analysis,
        rating: 4
      }

      assert {:ok, validation} = Enforcement.create_validation(attrs, actor: test_actor())

      assert validation.section == :benchmark_analysis
      assert validation.rating == 4
      assert validation.corrections == nil
    end

    test "creates validations for all section types", %{enrichment: enrichment, user: user} do
      sections = [
        :regulation_links,
        :benchmark_analysis,
        :pattern_detection,
        :layperson_summary,
        :professional_summary,
        :auto_tags,
        :overall
      ]

      for section <- sections do
        attrs = %{
          enrichment_id: enrichment.id,
          validated_by_login: user.login,
          section: section,
          rating: 4
        }

        assert {:ok, validation} = Enforcement.create_validation(attrs, actor: test_actor())
        assert validation.section == section
      end
    end
  end

  describe "enrichment_validation resource - validation rules" do
    test "requires enrichment_id", %{user: user} do
      attrs = %{
        validated_by_login: user.login,
        section: :regulation_links,
        rating: 5
      }

      assert {:error, %Ash.Error.Invalid{}} =
               Enforcement.create_validation(attrs, actor: test_actor())
    end

    test "requires validated_by_login", %{enrichment: enrichment} do
      attrs = %{
        enrichment_id: enrichment.id,
        section: :regulation_links,
        rating: 5
      }

      assert {:error, %Ash.Error.Invalid{}} =
               Enforcement.create_validation(attrs, actor: test_actor())
    end

    test "requires section", %{enrichment: enrichment, user: user} do
      attrs = %{
        enrichment_id: enrichment.id,
        validated_by_login: user.login,
        rating: 5
      }

      assert {:error, %Ash.Error.Invalid{}} =
               Enforcement.create_validation(attrs, actor: test_actor())
    end

    test "requires rating", %{enrichment: enrichment, user: user} do
      attrs = %{
        enrichment_id: enrichment.id,
        validated_by_login: user.login,
        section: :regulation_links
      }

      assert {:error, %Ash.Error.Invalid{}} =
               Enforcement.create_validation(attrs, actor: test_actor())
    end

    test "enforces rating between 1 and 5", %{enrichment: enrichment, user: user} do
      # Test rating too low
      attrs_low = %{
        enrichment_id: enrichment.id,
        validated_by_login: user.login,
        section: :regulation_links,
        rating: 0
      }

      assert {:error, %Ash.Error.Invalid{}} =
               Enforcement.create_validation(attrs_low, actor: test_actor())

      # Test rating too high
      attrs_high = %{
        enrichment_id: enrichment.id,
        validated_by_login: user.login,
        section: :regulation_links,
        rating: 6
      }

      assert {:error, %Ash.Error.Invalid{}} =
               Enforcement.create_validation(attrs_high, actor: test_actor())

      # Test valid ratings
      for rating <- 1..5 do
        attrs = %{
          enrichment_id: enrichment.id,
          validated_by_login: user.login,
          section: :"section_#{rating}",
          rating: rating
        }

        # Use appropriate section enum values
        section =
          case rating do
            1 -> :regulation_links
            2 -> :benchmark_analysis
            3 -> :pattern_detection
            4 -> :layperson_summary
            5 -> :professional_summary
          end

        attrs = Map.put(attrs, :section, section)

        case Enforcement.create_validation(attrs, actor: test_actor()) do
          {:ok, validation} ->
            assert validation.rating == rating

          {:error, error} ->
            # May fail due to unique constraint if already created
            flunk("Failed to create validation: #{inspect(error)}")
        end
      end
    end

    test "prevents duplicate validation for same section by same user", %{
      enrichment: enrichment,
      user: user
    } do
      attrs = %{
        enrichment_id: enrichment.id,
        validated_by_login: user.login,
        section: :regulation_links,
        rating: 5
      }

      # First validation succeeds
      assert {:ok, _validation} = Enforcement.create_validation(attrs, actor: test_actor())

      # Second validation for same section by same user should fail
      assert {:error, %Ash.Error.Invalid{}} =
               Enforcement.create_validation(attrs, actor: test_actor())
    end

    test "allows different users to validate same section", %{enrichment: enrichment, user: user} do
      # A second validator
      user2 = %{login: "testvalidator2#{System.unique_integer([:positive])}"}

      # First user validates
      attrs1 = %{
        enrichment_id: enrichment.id,
        validated_by_login: user.login,
        section: :regulation_links,
        rating: 5
      }

      assert {:ok, _} = Enforcement.create_validation(attrs1, actor: test_actor())

      # Second user validates same section - should succeed
      attrs2 = %{
        enrichment_id: enrichment.id,
        validated_by_login: user2.login,
        section: :regulation_links,
        rating: 4
      }

      assert {:ok, validation2} = Enforcement.create_validation(attrs2, actor: test_actor())
      assert validation2.validated_by_login == user2.login
    end

    test "allows same user to validate different sections", %{enrichment: enrichment, user: user} do
      # Validate regulation_links
      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      # Validate benchmark_analysis - should succeed
      {:ok, validation2} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 4
          },
          actor: test_actor()
        )

      assert validation2.section == :benchmark_analysis
    end
  end

  describe "enrichment_validation resource - query actions" do
    test "queries validations by enrichment", %{enrichment: enrichment, user: user} do
      # Create multiple validations for the enrichment
      {:ok, _v1} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      {:ok, _v2} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 4
          },
          actor: test_actor()
        )

      # Query all validations for this enrichment
      {:ok, validations} =
        Enforcement.list_validations_by_enrichment(enrichment.id, actor: test_actor())

      assert length(validations) == 2
      assert Enum.all?(validations, fn v -> v.enrichment_id == enrichment.id end)
    end

    test "queries validations by validator login", %{
      enrichment: enrichment,
      user: user,
      test_case: test_case
    } do
      # Create another enrichment
      {:ok, enrichment2} =
        Enforcement.create_enrichment(
          %{
            case_id: test_case.id,
            professional_summary: "Another case enrichment",
            model_version: "gpt-4"
          },
          actor: test_actor()
        )

      # Create validations by same user on different enrichments
      {:ok, _v1} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      {:ok, _v2} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment2.id,
            validated_by_login: user.login,
            section: :professional_summary,
            rating: 4
          },
          actor: test_actor()
        )

      # Query all validations by this user
      {:ok, validations} =
        Enforcement.list_validations_by_validator(user.login, actor: test_actor())

      assert length(validations) == 2
      assert Enum.all?(validations, fn v -> v.validated_by_login == user.login end)
    end

    test "queries validations by section", %{enrichment: enrichment, user: user} do
      # Create validations for different sections
      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 4
          },
          actor: test_actor()
        )

      # Query by specific section
      {:ok, reg_validations} =
        Enforcement.list_validations_by_section(:regulation_links, actor: test_actor())

      assert length(reg_validations) >= 1
      assert Enum.all?(reg_validations, fn v -> v.section == :regulation_links end)
    end

    test "queries high quality validations (4-5 stars)", %{enrichment: enrichment, user: user} do
      # Create mix of ratings
      {:ok, _low} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 2
          },
          actor: test_actor()
        )

      {:ok, _high1} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 4
          },
          actor: test_actor()
        )

      {:ok, _high2} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :pattern_detection,
            rating: 5
          },
          actor: test_actor()
        )

      # Query high quality validations
      {:ok, high_quality} = Enforcement.list_high_quality_validations(actor: test_actor())

      # Should only include ratings >= 4
      assert Enum.all?(high_quality, fn v -> v.rating >= 4 end)
    end

    test "queries validations needing attention (1-2 stars)", %{
      enrichment: enrichment,
      user: user
    } do
      # Create mix of ratings
      {:ok, _low1} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 1
          },
          actor: test_actor()
        )

      {:ok, _low2} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 2
          },
          actor: test_actor()
        )

      {:ok, _high} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :pattern_detection,
            rating: 5
          },
          actor: test_actor()
        )

      # Query validations needing attention
      {:ok, needs_attention} = Enforcement.list_validations_needing_attention(actor: test_actor())

      # Should only include ratings <= 2
      assert Enum.all?(needs_attention, fn v -> v.rating <= 2 end)
    end

    test "queries recent validations (last 30 days)", %{enrichment: enrichment, user: user} do
      {:ok, validation} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      {:ok, recent} = Enforcement.list_recent_validations(actor: test_actor())

      # Should include our just-created validation
      assert Enum.any?(recent, fn v -> v.id == validation.id end)
    end
  end

  describe "enrichment_validation resource - update and delete" do
    test "updates validation rating and corrections", %{enrichment: enrichment, user: user} do
      {:ok, validation} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 4,
            corrections: "Original corrections"
          },
          actor: test_actor()
        )

      # Update validation
      {:ok, updated} =
        Enforcement.update_validation(
          validation,
          %{
            rating: 5,
            corrections: "Updated corrections after review"
          },
          actor: test_actor()
        )

      assert updated.rating == 5
      assert updated.corrections == "Updated corrections after review"

      # enrichment_id, user_id, section should be immutable
      assert updated.enrichment_id == enrichment.id
      assert updated.validated_by_login == user.login
      assert updated.section == :regulation_links
    end

    test "destroys validation", %{enrichment: enrichment, user: user} do
      {:ok, validation} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      assert :ok = Enforcement.destroy_validation(validation, actor: test_actor())

      # Should not be found
      assert_raise Ash.Error.Invalid, fn ->
        Enforcement.get_validation!(validation.id, actor: test_actor())
      end
    end
  end

  describe "enrichment_validation resource - calculations" do
    test "is_positive calculation for high ratings", %{enrichment: enrichment, user: user} do
      {:ok, high_rating} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      loaded =
        Enforcement.get_validation!(high_rating.id, load: [:is_positive], actor: test_actor())

      assert loaded.is_positive == true

      {:ok, low_rating} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 2
          },
          actor: test_actor()
        )

      loaded2 =
        Enforcement.get_validation!(low_rating.id, load: [:is_positive], actor: test_actor())

      assert loaded2.is_positive == false
    end

    test "is_negative calculation for low ratings", %{enrichment: enrichment, user: user} do
      {:ok, low_rating} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 1
          },
          actor: test_actor()
        )

      loaded =
        Enforcement.get_validation!(low_rating.id, load: [:is_negative], actor: test_actor())

      assert loaded.is_negative == true

      {:ok, high_rating} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 5
          },
          actor: test_actor()
        )

      loaded2 =
        Enforcement.get_validation!(high_rating.id, load: [:is_negative], actor: test_actor())

      assert loaded2.is_negative == false
    end

    test "has_corrections calculation", %{enrichment: enrichment, user: user} do
      {:ok, with_corrections} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 4,
            corrections: "Some corrections here"
          },
          actor: test_actor()
        )

      loaded =
        Enforcement.get_validation!(with_corrections.id,
          load: [:has_corrections],
          actor: test_actor()
        )

      assert loaded.has_corrections == true

      {:ok, without_corrections} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 5
          },
          actor: test_actor()
        )

      loaded2 =
        Enforcement.get_validation!(without_corrections.id,
          load: [:has_corrections],
          actor: test_actor()
        )

      assert loaded2.has_corrections == false
    end
  end

  describe "enrichment_validation resource - helper functions" do
    test "calculates validation percentage for enrichment", %{enrichment: enrichment, user: user} do
      # Create validations for 3 out of 5 main sections
      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 4
          },
          actor: test_actor()
        )

      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :pattern_detection,
            rating: 5
          },
          actor: test_actor()
        )

      # Calculate percentage (3 out of 5 sections = 60%)
      percentage =
        EhsEnforcement.Enforcement.EnrichmentValidation.calculate_validation_percentage(
          enrichment.id,
          actor: test_actor()
        )

      assert percentage == 60
    end

    test "calculates average rating for enrichment", %{enrichment: enrichment, user: user} do
      # Create validations with different ratings
      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 4
          },
          actor: test_actor()
        )

      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :pattern_detection,
            rating: 3
          },
          actor: test_actor()
        )

      # Calculate average (5 + 4 + 3 = 12 / 3 = 4.0)
      average =
        EhsEnforcement.Enforcement.EnrichmentValidation.calculate_average_rating(enrichment.id,
          actor: test_actor()
        )

      assert average == 4.0
    end

    test "calculates reputation score for user", %{
      enrichment: enrichment,
      user: user,
      test_case: test_case
    } do
      # Create multiple high-quality validations (4-5 stars)
      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :benchmark_analysis,
            rating: 4
          },
          actor: test_actor()
        )

      # Create another enrichment and validation
      {:ok, enrichment2} =
        Enforcement.create_enrichment(
          %{
            case_id: test_case.id,
            professional_summary: "Another enrichment",
            model_version: "gpt-4"
          },
          actor: test_actor()
        )

      {:ok, _} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment2.id,
            validated_by_login: user.login,
            section: :professional_summary,
            rating: 5
          },
          actor: test_actor()
        )

      # Calculate reputation score (should be 3 high-quality validations)
      score =
        EhsEnforcement.Enforcement.EnrichmentValidation.calculate_reputation_score(user.login,
          actor: test_actor()
        )

      assert score == 3
    end
  end

  describe "enrichment_validation resource - relationships" do
    test "loads enrichment relationship", %{enrichment: enrichment, user: user} do
      {:ok, validation} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      loaded =
        Enforcement.get_validation!(validation.id, load: [:enrichment], actor: test_actor())

      assert loaded.enrichment.id == enrichment.id
      assert loaded.enrichment.model_version == "gpt-4-turbo"
    end

    test "names the validator by login, with no user relationship (step 4b)", %{
      enrichment: enrichment,
      user: user
    } do
      {:ok, validation} =
        Enforcement.create_validation(
          %{
            enrichment_id: enrichment.id,
            validated_by_login: user.login,
            section: :regulation_links,
            rating: 5
          },
          actor: test_actor()
        )

      assert Enforcement.get_validation!(validation.id, actor: test_actor()).validated_by_login ==
               user.login

      assert_raise Ash.Error.Invalid, ~r/:user is not a valid load/, fn ->
        Enforcement.get_validation!(validation.id, load: [:user], actor: test_actor())
      end
    end
  end
end
