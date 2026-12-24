defmodule EhsEnforcement.Scraping.Api.NrwCoordinatorParseTest do
  # Not async: it changes the :ai_enrichment application env.
  use ExUnit.Case, async: false

  alias EhsEnforcement.Scraping.Api.NrwCoordinator
  alias EhsEnforcement.Scraping.Nrw.NrwArticleParser
  alias EhsEnforcement.Scraping.Nrw.NrwNewsScraper

  @moduletag :capture_log
  @fixtures_path "test/fixtures/nrw"

  setup do
    original = Application.fetch_env(:ehs_enforcement, :ai_enrichment)

    on_exit(fn ->
      case original do
        {:ok, config} -> Application.put_env(:ehs_enforcement, :ai_enrichment, config)
        :error -> Application.delete_env(:ehs_enforcement, :ai_enrichment)
      end
    end)

    :ok
  end

  defp article(name) do
    html = File.read!(Path.join(@fixtures_path, name))

    {:ok, article} =
      NrwNewsScraper.parse_article_html(html, "https://naturalresources.wales/news/#{name}")

    article
  end

  defp ai_off do
    config = Application.get_env(:ehs_enforcement, :ai_enrichment, [])
    Application.put_env(:ehs_enforcement, :ai_enrichment, Keyword.put(config, :provider, ""))
  end

  describe "parse_article/1 with AI off (prod has no provider)" do
    test "uses the regex parser and extracts the fixture's cases" do
      ai_off()

      for name <- ["single_defendant_article.html", "multi_defendant_article.html"] do
        a = article(name)
        assert {:ok, cases} = NrwCoordinator.parse_article(a)
        assert {:ok, ^cases} = NrwArticleParser.parse_article(a)
        assert cases != [], "the regex parser found no case in #{name}"
      end
    end

    test "never raises on an empty provider" do
      ai_off()
      assert {:ok, _} = NrwCoordinator.parse_article(article("major_fine_article.html"))
    end
  end
end
