defmodule AccumulatorWeb.CLI.ErrorResponse do
  @moduledoc """
  Sends the error body used by every CLI API endpoint:
  `{"error": message, "details": changeset_errors}`.
  """

  import Plug.Conn

  def send(conn, status, message, details \\ nil) do
    body =
      if details,
        do: %{error: message, details: details},
        else: %{error: message}

    conn
    |> put_status(status)
    |> Phoenix.Controller.json(body)
  end

  def changeset_errors(%Ecto.Changeset{} = changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
