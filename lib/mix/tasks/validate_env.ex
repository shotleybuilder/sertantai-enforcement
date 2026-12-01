defmodule Mix.Tasks.ValidateEnv do
  @moduledoc """
  Validates that all required environment variables are set for production deployment.

  ## Usage

      mix validate_env

  ## Exit Codes

  - 0: All required variables are set
  - 1: One or more required variables are missing
  """

  use Mix.Task

  # Admin access is the admin gate's (oauth2-proxy, split step 8): the local
  # GitHub login and its variables were retired in step 4b.
  @required_vars [
    "SECRET_KEY_BASE",
    "DATABASE_URL",
    "SERTANTAI_AUTH_URL"
  ]

  @optional_vars [
    "PHX_HOST",
    "PORT"
  ]

  @impl Mix.Task
  @spec run(list()) :: no_return()
  def run(_args) do
    IO.puts("\n🔍 Validating Environment Configuration...\n")

    # Check required variables
    missing_required = check_required_vars()

    # Check optional variables
    check_optional_vars()

    # Summary
    IO.puts("\n" <> String.duplicate("=", 60))

    report(missing_required)
  end

  @spec report([String.t()]) :: no_return()
  defp report([]) do
    IO.puts("✅ VALIDATION PASSED")
    IO.puts("\nAll required environment variables are configured correctly.")
    System.halt(0)
  end

  defp report(missing_required) do
    IO.puts("❌ VALIDATION FAILED")
    IO.puts("\nMissing required variables:")
    Enum.each(missing_required, fn var -> IO.puts("  - #{var}") end)
    System.halt(1)
  end

  defp check_required_vars do
    IO.puts("📋 Required Variables:")

    missing =
      Enum.filter(@required_vars, fn var ->
        value = System.get_env(var)
        status = if is_nil(value) or value == "", do: "❌ MISSING", else: "✅ SET"
        display_value = if is_nil(value) or value == "", do: "", else: " (#{mask_value(value)})"
        IO.puts("  #{status} #{var}#{display_value}")

        is_nil(value) or value == ""
      end)

    missing
  end

  defp check_optional_vars do
    IO.puts("\n📝 Optional Variables:")

    Enum.each(@optional_vars, fn var ->
      value = System.get_env(var)

      case value do
        nil ->
          IO.puts("  ⚪ #{var} (not set, will use default)")

        "" ->
          IO.puts("  ⚪ #{var} (empty, will use default)")

        val ->
          IO.puts("  ✅ #{var} (#{mask_value(val)})")
      end
    end)
  end

  defp mask_value(value) when is_binary(value) do
    cond do
      String.length(value) <= 8 ->
        String.duplicate("*", String.length(value))

      String.starts_with?(value, "http") ->
        value

      true ->
        prefix = String.slice(value, 0..3)
        suffix = String.slice(value, -4..-1//1)
        "#{prefix}...#{suffix}"
    end
  end
end
