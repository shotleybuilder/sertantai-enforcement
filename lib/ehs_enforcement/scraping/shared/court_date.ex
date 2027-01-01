defmodule EhsEnforcement.Scraping.Shared.CourtDate do
  @moduledoc """
  Reads a court date from the sentences of an article or summary that are
  about the court outcome, so an incident date in another sentence ("caught
  fishing on 5 June") isn't taken. In each such sentence, in order:

  - a full date: "On the 13th February 2025, the company pleaded guilty";
  - a date without a year, with the year from an anchor (the article's
    publication date, or the last day of a yearly publication's year):
    "On the 3 September, Mr Chard was found guilty", "On Tuesday 24 May at
    Mold Magistrates Court, Mr Brennan pleaded guilty", "was today (June 1)
    sentenced". A day later than the anchor falls in the year before;
  - with `today: true`, "today" means the anchor itself ("the fine handed down
    by the court today"). Only for an anchor that is a real publication date.

  Scraped text often runs sentences together (".The company"), so a sentence
  also ends at a full stop followed directly by a capital.
  """

  @months ~w(january february march april may june july august september october november december)
  @month_re "(" <> Enum.join(@months, "|") <> ")"

  @court ~r/\b(court|guilty|sentenced|fined|convicted|pleaded|ordered to pay|single justice)\b/i

  # "13th February 2025" / "3 September, 2024".
  @full Regex.compile!(
          "\\b(\\d{1,2})(?:st|nd|rd|th)?\\s+" <> @month_re <> ",?\\s+(\\d{4})\\b",
          "iu"
        )

  # "on (the) 3 September" / "on Tuesday 24 May", not followed by a year.
  @day_month Regex.compile!(
               "\\bon\\s+(?:the\\s+)?(?:(?:mon|tues|wednes|thurs|fri|satur|sun)day\\s+)?" <>
                 "(?:the\\s+)?(\\d{1,2})(?:st|nd|rd|th)?\\s+" <>
                 @month_re <> "\\b(?!,?\\s*\\d{4})",
               "iu"
             )

  # "today (June 1)" / "(August 27)".
  @month_day Regex.compile!("\\(\\s*" <> @month_re <> "\\s+(\\d{1,2})\\s*\\)", "iu")

  @today ~r/\btoday\b/i

  @spec from_text(String.t() | nil, Date.t() | nil, keyword()) :: Date.t() | nil
  def from_text(text, anchor, opts \\ [])

  def from_text(text, %Date{} = anchor, opts) when is_binary(text) do
    sentences =
      text
      |> String.split(~r/(?<=[.!?])\s+|(?<=[a-z0-9)”"][.!?])(?=[A-Z“"])/u)
      |> Enum.filter(&Regex.match?(@court, &1))

    Enum.find_value(sentences, &sentence_date(&1, anchor)) ||
      if(Keyword.get(opts, :today, false), do: Enum.find_value(sentences, &today(&1, anchor)))
  end

  def from_text(_text, _anchor, _opts), do: nil

  defp sentence_date(sentence, anchor) do
    cond do
      match = Regex.run(@full, sentence) -> full(match)
      match = Regex.run(@day_month, sentence) -> day_month(match, anchor)
      match = Regex.run(@month_day, sentence) -> month_day(match, anchor)
      true -> nil
    end
  end

  defp today(sentence, anchor), do: if(Regex.match?(@today, sentence), do: anchor)

  defp full([_, day, month, year]), do: date(String.to_integer(year), month, day)

  defp day_month([_, day, month], anchor), do: yearless_date(day, month, anchor)
  defp month_day([_, month, day], anchor), do: yearless_date(day, month, anchor)

  defp yearless_date(day, month, anchor) do
    case date(anchor.year, month, day) do
      %Date{} = d -> if Date.after?(d, anchor), do: date(anchor.year - 1, month, day), else: d
      nil -> nil
    end
  end

  defp date(year, month, day) do
    month_num = Enum.find_index(@months, &(&1 == String.downcase(month))) + 1

    case Date.new(year, month_num, String.to_integer(day)) do
      {:ok, date} -> date
      _ -> nil
    end
  end
end
