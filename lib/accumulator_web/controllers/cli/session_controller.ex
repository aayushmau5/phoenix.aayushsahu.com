defmodule AccumulatorWeb.CLI.SessionController do
  use AccumulatorWeb, :controller

  alias Accumulator.Auth
  alias Accumulator.Auth.Info
  alias AccumulatorWeb.CLI.ErrorResponse

  @default_device "unknown device"

  def create(conn, %{"email" => email, "password" => password} = params)
      when is_binary(email) and is_binary(password) do
    if user = Auth.get_user_by_email_and_password(email, password) do
      device = device_name(params["device"])
      {:ok, token} = Auth.create_api_token(user, device, Info.ip_address(conn))
      json(conn, %{token: token, email: user.email})
    else
      invalid_login(conn)
    end
  end

  def create(conn, _params), do: invalid_login(conn)

  def delete(conn, _params) do
    :ok = Auth.delete_api_token(conn.assigns.api_token)
    send_resp(conn, :no_content, "")
  end

  def show(conn, _params) do
    json(conn, %{email: conn.assigns.current_user.email})
  end

  defp invalid_login(conn) do
    ErrorResponse.send(conn, :unauthorized, "invalid email or password")
  end

  defp device_name(device) when is_binary(device) do
    case String.trim(device) do
      "" -> @default_device
      device -> device
    end
  end

  defp device_name(_device), do: @default_device
end
