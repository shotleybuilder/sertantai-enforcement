defmodule EhsEnforcement.Grid.Error do
  @moduledoc """
  A query the grid rejects, with one of GridLite's query error codes
  (svelte-gridlite-kit#70). The controller sends it as 400
  `{"error": {"code", "message"}}`.

  Codes: `unknown_column`, `unknown_operator`, `invalid_descriptor`,
  `unsupported` and `page_size_too_large`.
  """

  @type code ::
          :unknown_column
          | :unknown_operator
          | :invalid_descriptor
          | :unsupported
          | :page_size_too_large

  defexception [:code, :message]

  @type t :: %__MODULE__{code: code(), message: String.t()}

  @spec new(code(), String.t()) :: t()
  def new(code, message), do: %__MODULE__{code: code, message: message}
end
