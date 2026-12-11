defmodule AccumulatorWeb.ApiAuthTest do
  use AccumulatorWeb.ConnCase, async: true

  import Accumulator.AuthFixtures

  alias Accumulator.Auth
  alias Accumulator.Auth.UserToken
  alias Accumulator.Repo
  alias AccumulatorWeb.ApiAuth

  setup %{conn: conn} do
    user = user_fixture()
    %{conn: conn, user: user, token: api_token_fixture(user)}
  end

  defp call(conn), do: ApiAuth.call(conn, ApiAuth.init([]))

  test "assigns the user for a valid token", %{conn: conn, user: user, token: token} do
    conn = conn |> put_req_header("authorization", "Bearer #{token}") |> call()

    refute conn.halted
    assert conn.assigns.current_user.id == user.id
    assert conn.assigns.api_token == token
  end

  test "halts with 401 without an authorization header", %{conn: conn} do
    conn = call(conn)

    assert conn.halted
    assert json_response(conn, 401) == %{"error" => "invalid or missing token"}
  end

  test "halts with 401 for a malformed header", %{conn: conn, token: token} do
    for header <- ["Token #{token}", "Bearer ", "Bearer not*base64"] do
      conn = conn |> put_req_header("authorization", header) |> call()

      assert conn.halted
      assert json_response(conn, 401)["error"]
    end
  end

  test "halts with 401 for a revoked token", %{conn: conn, token: token} do
    :ok = Auth.delete_api_token(token)

    conn = conn |> put_req_header("authorization", "Bearer #{token}") |> call()

    assert conn.halted
    assert json_response(conn, 401)
  end

  test "halts with 401 for an expired token", %{conn: conn, user: user, token: token} do
    expired = NaiveDateTime.add(NaiveDateTime.utc_now(:second), -366, :day)

    Repo.update_all(UserToken.user_and_contexts_query(user, ["api"]),
      set: [last_used_at: expired]
    )

    conn = conn |> put_req_header("authorization", "Bearer #{token}") |> call()

    assert conn.halted
    assert json_response(conn, 401)
  end

  test "stores only a hash of the token", %{user: user, token: token} do
    [stored] = Repo.all(UserToken.user_and_contexts_query(user, ["api"]))

    refute stored.token == token
    refute stored.token == Base.url_decode64!(token, padding: false)
    assert stored.device_info == "hexa CLI (test-device)"
  end
end
