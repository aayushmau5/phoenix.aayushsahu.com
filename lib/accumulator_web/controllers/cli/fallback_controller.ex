defmodule AccumulatorWeb.CLI.FallbackController do
  use AccumulatorWeb, :controller

  alias AccumulatorWeb.CLI.ErrorResponse

  def call(conn, {:error, %Ecto.Changeset{} = changeset}) do
    ErrorResponse.send(
      conn,
      :unprocessable_entity,
      "validation failed",
      ErrorResponse.changeset_errors(changeset)
    )
  end

  def call(conn, {:error, :not_found}) do
    ErrorResponse.send(conn, :not_found, "not found")
  end

  def call(conn, {:error, status, message}) do
    ErrorResponse.send(conn, status, message)
  end
end
