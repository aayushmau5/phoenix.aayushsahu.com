defmodule AccumulatorWeb.ApiAuth do
  @moduledoc """
  Authenticates API requests with an `Authorization: Bearer <token>`
  header. Assigns `:current_user` and `:api_token`, or halts with 401.
  """

  import Plug.Conn

  alias Accumulator.Auth
  alias Accumulator.Auth.User
  alias AccumulatorWeb.CLI.ErrorResponse

  def init(opts), do: opts

  def call(conn, _opts) do
    with {:ok, token} <- fetch_bearer_token(conn),
         %User{} = user <- Auth.get_user_by_api_token(token) do
      conn
      |> assign(:current_user, user)
      |> assign(:api_token, token)
    else
      _ ->
        conn
        |> ErrorResponse.send(:unauthorized, "invalid or missing token")
        |> halt()
    end
  end

  defp fetch_bearer_token(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] when token != "" -> {:ok, String.trim(token)}
      _ -> :error
    end
  end
end
