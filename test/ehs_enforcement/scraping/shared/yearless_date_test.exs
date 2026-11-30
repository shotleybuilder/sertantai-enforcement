defmodule EhsEnforcement.Scraping.Shared.YearlessDateTest do
  use ExUnit.Case, async: true

  alias EhsEnforcement.Scraping.Shared.YearlessDate

  describe "court_date/2" do
    test "NRW: the conviction day, not the incident day (verbatim, crosskeys article, 02 Oct 2024)" do
      text =
        "Stephen Chard, of Risca Road, Cross Keys was caught fishing by enforcement officers " <>
          "from Natural Resources Wales (NRW) on a stretch of the River Ebbw, near Waunfawr Park " <>
          "on 5 June earlier this year during a patrol. When questioned by officers, Mr Chard " <>
          "confirmed he did not hold a current Rod Licence. On the 3 September, Mr Chard was " <>
          "found guilty via the Single Justice Procedure and ordered to pay a total of £435.30."

      assert YearlessDate.court_date(text, ~D[2024-10-02]) == ~D[2024-09-03]
    end

    test "MCA: 'today (June 1)' with the publication's year (verbatim, mca 2021)" do
      text =
        "Craig Petre, aged 32, from Workington was today (June 1) sentenced at Hove Crown Court " <>
          "to 66 weeks imprisonment."

      assert YearlessDate.court_date(text, ~D[2021-12-31]) == ~D[2021-06-01]
    end

    test "MCA: 'has today (August 27) been fined'" do
      text =
        "The skipper of a cargo vessel has today (August 27) been fined after pleading guilty " <>
          "to causing a near collision with a passenger ship."

      assert YearlessDate.court_date(text, ~D[2021-12-31]) == ~D[2021-08-27]
    end

    test "a day later than the anchor falls in the year before" do
      text = "On 20 December, the company was fined £5,000 at Cardiff Magistrates' Court."
      assert YearlessDate.court_date(text, ~D[2024-01-10]) == ~D[2023-12-20]
    end

    test "a sentence with a full date is left to the date parsers" do
      text = "On 3 September 2024, the company was fined at Mold Magistrates' Court."
      assert YearlessDate.court_date(text, ~D[2024-10-02]) == nil
    end

    test "nil when no court sentence has a day and month" do
      assert YearlessDate.court_date("Officers patrolled on 5 June.", ~D[2024-10-02]) == nil
      assert YearlessDate.court_date("He was fined £200.", ~D[2024-10-02]) == nil
      assert YearlessDate.court_date(nil, ~D[2024-10-02]) == nil
      assert YearlessDate.court_date("On 3 September he was fined.", nil) == nil
    end
  end
end
