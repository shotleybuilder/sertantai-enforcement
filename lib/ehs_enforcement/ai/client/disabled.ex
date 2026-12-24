defmodule EhsEnforcement.AI.Client.Disabled do
  @moduledoc """
  The AI client when no provider is configured (`AI_ENRICHMENT_PROVIDER` unset,
  blank or `none`; prod has none since the split). Every call returns
  `{:error, :ai_disabled}`, so each caller takes its own error path, and NRW
  falls back to its regex parser, instead of raising.
  """

  @behaviour EhsEnforcement.AI.Client

  @impl true
  def complete(_messages, _opts \\ []), do: {:error, :ai_disabled}

  @impl true
  def health_check, do: {:error, :ai_disabled}
end
