defmodule EhsEnforcement.Scraping.Nrw.NrwArticleParserTest do
  use ExUnit.Case, async: true

  alias EhsEnforcement.Scraping.Nrw.NrwArticleParser
  alias EhsEnforcement.Scraping.Nrw.NrwNewsScraper
  alias EhsEnforcement.Scraping.Nrw.NrwNewsScraper.ScrapedArticle

  @moduletag :capture_log

  defp fixture(name) do
    html = File.read!(Path.join("test/fixtures/nrw", name))

    {:ok, article} =
      NrwNewsScraper.parse_article_html(html, "https://naturalresources.wales/news/#{name}")

    article
  end

  describe "the hearing date" do
    test "is the court date in the text, not the publication date (real article)" do
      # Published 2 October 2024; "On the 3 September, ... was found guilty".
      article = fixture("crosskeys_rod_licence_article.html")
      assert article.publication_date == ~D[2024-10-02]

      assert {:ok, [parsed]} = NrwArticleParser.parse_article(article)
      assert parsed.hearing_date == ~D[2024-09-03]
      assert parsed.hearing_date_basis == :court
    end

    test "falls back to the publication date only when the text has no court date, and says so" do
      article = %ScrapedArticle{
        url: "https://naturalresources.wales/news/no-court-date",
        title: "Angler fined for fishing without a licence",
        publication_date: ~D[2024-05-10],
        content:
          "John Smith, 45, of Newport was fined £300 and ordered to pay costs of £150 " <>
            "after he pleaded guilty to fishing without a rod licence."
      }

      assert {:ok, [parsed]} = NrwArticleParser.parse_article(article)
      assert parsed.hearing_date == ~D[2024-05-10]
      assert parsed.hearing_date_basis == :published
    end

    test "takes a full court date from the older patterns" do
      article = %ScrapedArticle{
        url: "https://naturalresources.wales/news/court-date",
        title: "Company fined for pollution",
        publication_date: ~D[2024-02-20],
        content:
          "Acme Waste Ltd was fined £5,000 at Cardiff Magistrates Court on 5 January 2024 " <>
            "for pollution offences."
      }

      assert {:ok, [parsed]} = NrwArticleParser.parse_article(article)
      assert parsed.hearing_date == ~D[2024-01-05]
      assert parsed.hearing_date_basis == :court
    end
  end
end
