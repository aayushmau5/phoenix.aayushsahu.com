defmodule Accumulator.AuthFixtures do
  @moduledoc false

  alias Accumulator.Auth
  alias Accumulator.Auth.User
  alias Accumulator.Repo

  def valid_password, do: "correct horse battery staple"

  def user_fixture(email \\ "user#{System.unique_integer([:positive])}@example.com") do
    Repo.insert!(%User{email: email, hashed_password: Bcrypt.hash_pwd_salt(valid_password())})
  end

  def api_token_fixture(user) do
    {:ok, token} = Auth.create_api_token(user, "test-device", "127.0.0.1")
    token
  end
end
