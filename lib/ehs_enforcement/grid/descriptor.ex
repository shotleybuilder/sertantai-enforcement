defmodule EhsEnforcement.Grid.Descriptor do
  @moduledoc """
  Decodes the protocol's `d` parameter: a GridLite descriptor as UTF-8 JSON,
  base64url without padding (svelte-gridlite-kit#70). The result must be a
  JSON object; anything else is `invalid_descriptor`.
  """

  alias EhsEnforcement.Grid.Error

  @spec decode(String.t() | nil) :: {:ok, map()} | {:error, Error.t()}
  def decode(nil), do: {:error, Error.new(:invalid_descriptor, "d is required")}

  def decode(d) when is_binary(d) do
    with {:ok, json} <- base64url(d),
         true <- String.valid?(json) || {:error, :utf8},
         {:ok, %{} = map} <- Jason.decode(json) do
      {:ok, map}
    else
      {:ok, _not_an_object} -> {:error, Error.new(:invalid_descriptor, "d is not an object")}
      _ -> {:error, Error.new(:invalid_descriptor, "d is not JSON")}
    end
  end

  # Accept padded input too, as the kit's decoder does.
  defp base64url(d) do
    case Base.url_decode64(String.trim_trailing(d, "="), padding: false) do
      {:ok, bin} -> {:ok, bin}
      :error -> {:error, :base64}
    end
  end
end
