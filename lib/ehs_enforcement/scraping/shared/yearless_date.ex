defmodule EhsEnforcement.Scraping.Shared.YearlessDate do
  @moduledoc """
  Reads a court date written without a year ("On the 3 September, Mr Chard was
  found guilty", "was today (June 1) sentenced") and takes the year from an
  anchor: the article's publication date, or the last day of a yearly
  publication's year.

  Only sentences about the court outcome count, so an incident date in another
  sentence ("caught fishing on 5 June") isn't taken. A day later than the
  anchor falls in the year before (a January article about a December
  hearing). A date with its own year is left to `DateParser`.
  """

  @months ~w(january february march april may june july august september october november december)
  @month_re "(" <> Enum.join(@months, "|") <> ")"

  @court ~r/\b(court|guilty|sentenced|fined|convicted|pleaded|ordered to pay|single justice)\b/i

  # "on (the) 3 September" / "3rd September", not followed by a year.
  @day_month Regex.compile!(
               "\\bon\\s+(?:the\\s+)?(\\d{1,2})(?:st|nd|rd|th)?\\s+" <>
                 @month_re <> "\\b(?!,?\\s*\\d{4})",
               "iu"
             )

  # "today (June 1)" / "(August 27)".
  @month_day Regex.compile!("\\(\\s*" <> @month_re <> "\\s+(\\d{1,2})\\s*\\)", "iu")

  @spec court_date(String.t() | nil, Date.t() | nil) :: Date.t() | nil
  def court_date(text, %Date{} = anchor) when is_binary(text) do
    text
    |> String.split(~r/(?<=[.!?])\s+/u)
    |> Enum.filter(&Regex.match?(@court, &1))
    |> Enum.find_value(&sentence_date(&1, anchor))
  end

  def court_date(_text, _anchor), do: nil

  defp sentence_date(sentence, anchor) do
    case {Regex.run(@day_month, sentence), Regex.run(@month_day, sentence)} do
      {[_, day, month], _} -> build(day, month, anchor)
      {nil, [_, month, day]} -> build(day, month, anchor)
      _ -> nil
    end
  end

  defp build(day, month, anchor) do
    month_num = Enum.find_index(@months, &(&1 == String.downcase(month))) + 1
    day = String.to_integer(day)

    case Date.new(anchor.year, month_num, day) do
      {:ok, date} ->
        if Date.after?(date, anchor), do: previous_year(day, month_num, anchor), else: date

      _ ->
        nil
    end
  end

  defp previous_year(day, month, anchor) do
    case Date.new(anchor.year - 1, month, day) do
      {:ok, date} -> date
      _ -> nil
    end
  end
end
