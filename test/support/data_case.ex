defmodule Accumulator.DataCase do
  @moduledoc """
  The test case for tests that need the data layer.

  Each test runs inside a SQL sandbox transaction that is rolled back
  when the test ends.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      alias Accumulator.Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import Accumulator.DataCase
    end
  end

  setup tags do
    Accumulator.DataCase.setup_sandbox(tags)
    :ok
  end

  def setup_sandbox(tags) do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(Accumulator.Repo, shared: not tags[:async])
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
  end

  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
