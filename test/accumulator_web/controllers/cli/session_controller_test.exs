defmodule AccumulatorWeb.CLI.SessionControllerTest do
  use AccumulatorWeb.ConnCase, async: true

  import Accumulator.AuthFixtures
  import AccumulatorWeb.CLICase

  alias Accumulator.Auth

  setup do
    %{user: user_fixture()}
  end

  describe "POST /api/cli/login" do
    test "returns a token for valid credentials", %{conn: conn, user: user} do
      params = %{email: user.email, password: valid_password(), device: "laptop"}
      conn = post(conn, ~p"/api/cli/login", params)

      assert %{"token" => token, "email" => email} = json_response(conn, 200)
      assert email == user.email
      assert Auth.get_user_by_api_token(token).id == user.id

      session = Enum.find(Auth.get_all_sessions(), &(&1.context == "api"))
      assert session.device_info == "hexa CLI (laptop)"
      assert session.ip_address == "127.0.0.1"
    end

    test "returns the same 401 for a wrong password and an unknown email", %{
      conn: conn,
      user: user
    } do
      wrong_password = post(conn, ~p"/api/cli/login", %{email: user.email, password: "nope"})
      unknown_email = post(conn, ~p"/api/cli/login", %{email: "x@example.com", password: "nope"})

      assert json_response(wrong_password, 401) == json_response(unknown_email, 401)
      assert json_response(wrong_password, 401) == %{"error" => "invalid email or password"}
    end

    test "returns 401 when fields are missing", %{conn: conn} do
      assert json_response(post(conn, ~p"/api/cli/login", %{}), 401)
    end
  end

  describe "GET /api/cli/me" do
    test "returns the email", %{conn: conn, user: user} do
      conn = conn |> authenticate(api_token_fixture(user)) |> get(~p"/api/cli/me")
      assert json_response(conn, 200) == %{"email" => user.email}
    end

    test "returns 401 without a token", %{conn: conn} do
      assert json_response(get(conn, ~p"/api/cli/me"), 401)
    end
  end

  describe "DELETE /api/cli/logout" do
    test "revokes the token", %{conn: conn, user: user} do
      token = api_token_fixture(user)

      conn = conn |> authenticate(token) |> delete(~p"/api/cli/logout")

      assert response(conn, 204)
      assert Auth.get_user_by_api_token(token) == nil
    end

    test "returns 401 without a token", %{conn: conn} do
      assert json_response(delete(conn, ~p"/api/cli/logout"), 401)
    end
  end
end
