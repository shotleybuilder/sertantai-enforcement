defmodule EhsEnforcement.Scraping.Shared.CourtDateTest do
  use ExUnit.Case, async: true

  alias EhsEnforcement.Scraping.Shared.CourtDate

  describe "from_text/3" do
    test "NRW: the conviction day, not the incident day (verbatim, crosskeys article, 02 Oct 2024)" do
      text =
        "Stephen Chard, of Risca Road, Cross Keys was caught fishing by enforcement officers " <>
          "from Natural Resources Wales (NRW) on a stretch of the River Ebbw, near Waunfawr Park " <>
          "on 5 June earlier this year during a patrol. When questioned by officers, Mr Chard " <>
          "confirmed he did not hold a current Rod Licence. On the 3 September, Mr Chard was " <>
          "found guilty via the Single Justice Procedure and ordered to pay a total of £435.30."

      assert CourtDate.from_text(text, ~D[2024-10-02]) == ~D[2024-09-03]
    end

    test "NRW: a weekday before the day (verbatim, dee estuary cockle article, 31 May 2022)" do
      text =
        "Mr Brennan was invited for an Interview, which he attended on 21 November 2021, " <>
          "where he admitted illegally harvesting Dee Estuary Cockle on all four occasions. " <>
          "On Tuesday 24 May at Mold Magistrates Court, Mr Brennan pleaded guilty to all four " <>
          "charges of fishing for shellfish, namely Cockles without a licence."

      assert CourtDate.from_text(text, ~D[2022-05-31]) == ~D[2022-05-24]
    end

    test "NRW: 'On Thursday 26 May, Mr Wright was found guilty' (gold panning, 27 May 2022)" do
      text = "On Thursday 26 May, Mr Wright was found guilty of illegal gold panning."
      assert CourtDate.from_text(text, ~D[2022-05-27]) == ~D[2022-05-26]
    end

    test "MCA: 'today (June 1)' with the publication's year (verbatim, mca 2021)" do
      text =
        "Craig Petre, aged 32, from Workington was today (June 1) sentenced at Hove Crown Court " <>
          "to 66 weeks imprisonment."

      assert CourtDate.from_text(text, ~D[2021-12-31]) == ~D[2021-06-01]
    end

    test "MCA: 'has today (August 27) been fined'" do
      text =
        "The skipper of a cargo vessel has today (August 27) been fined after pleading guilty " <>
          "to causing a near collision with a passenger ship."

      assert CourtDate.from_text(text, ~D[2021-12-31]) == ~D[2021-08-27]
    end

    test "a day later than the anchor falls in the year before" do
      text = "On 20 December, the company was fined £5,000 at Cardiff Magistrates' Court."
      assert CourtDate.from_text(text, ~D[2024-01-10]) == ~D[2023-12-20]
    end

    test "a full date in a court sentence is taken as it is" do
      text = "On 3 September 2024, the company was fined at Mold Magistrates' Court."
      assert CourtDate.from_text(text, ~D[2024-10-02]) == ~D[2024-09-03]
    end

    test "NRW: run-together sentences and an ordinal full date (verbatim, Welsh Water, 23 Jun 2025)" do
      text =
        "Dŵr Cymru Welsh Water has been fined £90,000 for recurring pollution incidents on the " <>
          "Gwent levels.The company was also ordered to pay costs and a surcharge of £18,320.77." <>
          "On the 13th February 2025, the company pleaded guilty to four charges of discharging " <>
          "sewage to the environment."

      # "has been fined" has no date; the guilty plea's sentence does.
      assert CourtDate.from_text(text, ~D[2025-06-23]) == ~D[2025-02-13]
    end

    test "'the court today' is the publication date, only with today: true" do
      text =
        "NRW received a report in February 2023.“While the fine handed down by the court today " <>
          "reflects the severity of the incidents, we are disappointed.”"

      assert CourtDate.from_text(text, ~D[2025-06-23], today: true) == ~D[2025-06-23]
      assert CourtDate.from_text(text, ~D[2025-06-23]) == nil
    end

    test "an undated verdict stays undated (verbatim, Rhydsais, 26 Jun 2024)" do
      text =
        "A family farm business at Rhydsais Farm in Talgarreg, Ceredigion has been found guilty " <>
          "of an environmental crime after the catastrophic collapse of their slurry store."

      assert CourtDate.from_text(text, ~D[2024-06-26], today: true) == nil
    end

    test "nil when no court sentence has a day and month" do
      assert CourtDate.from_text("Officers patrolled on 5 June.", ~D[2024-10-02]) == nil
      assert CourtDate.from_text("He was fined £200.", ~D[2024-10-02]) == nil
      assert CourtDate.from_text(nil, ~D[2024-10-02]) == nil
      assert CourtDate.from_text("On 3 September he was fined.", nil) == nil
    end
  end
end
