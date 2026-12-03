defmodule EhsEnforcement.DataCase do
  @moduledoc """
  This module defines the setup for tests requiring
  access to the application's data layer.

  You may define functions here to be used as helpers in
  your tests.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use EhsEnforcement.DataCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      alias EhsEnforcement.Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import EhsEnforcement.DataCase
      import EhsEnforcement.TestActor

      # Ash imports for testing
      import Ash.Query
    end
  end

  setup tags do
    EhsEnforcement.DataCase.setup_sandbox(tags)
    :ok
  end

  @doc """
  Sets up the sandbox based on the test tags.
  """
  def setup_sandbox(tags) do
    # A test tagged `ownership_timeout: ms` (the release memory test) may hold
    # its connection longer than the sandbox's 2 minutes.
    pid =
      Ecto.Adapters.SQL.Sandbox.start_owner!(EhsEnforcement.Repo,
        shared: not tags[:async],
        ownership_timeout: tags[:ownership_timeout] || 120_000
      )

    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
  end

  @doc """
  A helper that transforms changeset errors into a map of messages.

      assert {:error, changeset} = SomeResource.create(%{name: ""})
      assert "can't be blank" in errors_on(changeset).name

  """
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
