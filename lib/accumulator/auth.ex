defmodule Accumulator.Auth do
  @moduledoc """
  The Auth context.
  """

  import Ecto.Query, warn: false
  alias Accumulator.Repo

  alias Accumulator.Auth.{User, UserToken}

  ## Database getters

  @doc """
  Gets a user by email and password.

  ## Examples

      iex> get_user_by_email_and_password("foo@example.com", "correct_password")
      %User{}

      iex> get_user_by_email_and_password("foo@example.com", "invalid_password")
      nil

  """
  def get_user_by_email_and_password(email, password)
      when is_binary(email) and is_binary(password) do
    user = Repo.get_by(User, email: email)
    if User.valid_password?(user, password), do: user
  end

  ## Session

  def get_all_sessions() do
    Repo.all(UserToken)
  end

  def delete_session_by_id(id) do
    query = from(t in UserToken, where: t.id == ^id)
    Repo.delete_all(query)
  end

  @doc """
  Generates a session token.
  """
  def generate_user_session_token(user, connection_info) do
    {token, user_token} = UserToken.build_session_token(user)

    user_token =
      user_token
      |> Map.put(:ip_address, connection_info.ip_address)
      |> Map.put(:location, connection_info.location)
      |> Map.put(:device_info, connection_info.device_info)

    Repo.insert!(user_token)
    token
  end

  @doc """
  Gets the user with the given signed token.
  """
  def get_user_by_session_token(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)
    Repo.one(query)
  end

  @doc """
  Extends the life of a session token that is in use.

  Returns `:refreshed` when the token's last use was pushed forward,
  or `:unchanged` when it was already refreshed recently.
  """
  def touch_session_token(token) do
    case Repo.update_all(UserToken.touch_session_token_query(token), []) do
      {0, _} -> :unchanged
      {_count, _} -> :refreshed
    end
  end

  @doc """
  Deletes the signed token with the given context.
  """
  def delete_user_session_token(token) do
    Repo.delete_all(UserToken.token_and_context_query(token, "session"))
    :ok
  end

  ## API tokens

  @device_name_max_length 100

  @doc """
  Creates a bearer token for the hexa CLI and returns its encoded value.
  """
  def create_api_token(user, device_name, ip_address \\ nil) do
    {token, user_token} = UserToken.build_api_token(user)

    user_token
    |> Map.put(
      :device_info,
      "hexa CLI (#{String.slice(device_name, 0, @device_name_max_length)})"
    )
    |> Map.put(:ip_address, ip_address)
    |> Repo.insert!()

    {:ok, token}
  end

  @doc """
  Gets the user for the given API token, or nil when the token is unknown,
  malformed or expired. Extends the token's life when it is used.
  """
  def get_user_by_api_token(token) when is_binary(token) do
    with {:ok, query} <- UserToken.verify_api_token_query(token),
         %User{} = user <- Repo.one(query) do
      {:ok, touch_query} = UserToken.touch_api_token_query(token)
      Repo.update_all(touch_query, [])
      user
    else
      _ -> nil
    end
  end

  @doc """
  Deletes the given API token.
  """
  def delete_api_token(token) when is_binary(token) do
    with {:ok, query} <- UserToken.api_token_query(token) do
      Repo.delete_all(query)
    end

    :ok
  end
end
