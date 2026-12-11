defmodule AccumulatorWeb.CLI.BinController do
  use AccumulatorWeb, :controller

  alias Accumulator.Pastes

  action_fallback AccumulatorWeb.CLI.FallbackController

  @max_files 20
  @max_file_size 500_000_000
  @default_expire "1d"
  @expire_error "expire must look like 30m, 12h or 7d"

  def index(conn, _params) do
    render(conn, :index, pastes: Pastes.get_all_pastes())
  end

  def show(conn, %{"id" => id}) do
    with {:ok, paste} <- fetch_paste(id) do
      render(conn, :show, paste: paste)
    end
  end

  def create(conn, params) do
    files = List.wrap(params["files"])

    with {:ok, {duration, unit}} <- parse_expire(Map.get(params, "expire", @default_expire)),
         :ok <- validate_files(files),
         attrs = paste_attrs(params, duration, unit),
         {:ok, paste} <- Pastes.create_paste_with_files(attrs, Enum.map(files, &to_upload/1)) do
      conn
      |> put_status(:created)
      |> render(:show, paste: paste)
    end
  end

  def update(conn, %{"id" => id} = params) do
    with {:ok, paste} <- fetch_paste(id),
         {:ok, {duration, unit}} <- parse_expire(Map.get(params, "expire")),
         attrs = paste_attrs(params, duration, unit),
         {:ok, paste} <- Pastes.update_paste(paste, attrs) do
      render(conn, :show, paste: paste)
    end
  end

  def delete(conn, %{"id" => id}) do
    with {:ok, paste} <- fetch_paste(id),
         :ok <- Pastes.delete_paste(paste.id) do
      send_resp(conn, :no_content, "")
    end
  end

  defp fetch_paste(id) do
    with {id, ""} <- Integer.parse(id),
         %Pastes.Paste{} = paste <- Pastes.get_paste(id) do
      {:ok, paste}
    else
      _ -> {:error, :not_found}
    end
  end

  defp parse_expire(nil), do: {:ok, {0, :minute}}

  defp parse_expire(expire) do
    case Pastes.parse_expire(expire) do
      {:ok, duration} -> {:ok, duration}
      :error -> {:error, 422, @expire_error}
    end
  end

  defp paste_attrs(params, duration, unit) do
    params
    |> Map.take(["title", "content"])
    |> Map.merge(%{"time_duration" => duration, "time_type" => Atom.to_string(unit)})
  end

  defp validate_files(files) do
    cond do
      length(files) > @max_files ->
        {:error, 422, "a bin can have at most #{@max_files} files"}

      not Enum.all?(files, &match?(%Plug.Upload{}, &1)) ->
        {:error, 422, "files must be file uploads"}

      file = Enum.find(files, &(file_size(&1) > @max_file_size)) ->
        {:error, 413, "#{file.filename} is larger than 500 MB"}

      true ->
        :ok
    end
  end

  defp file_size(%Plug.Upload{path: path}) do
    case File.stat(path) do
      {:ok, %File.Stat{size: size}} -> size
      {:error, _} -> 0
    end
  end

  defp to_upload(%Plug.Upload{} = upload) do
    %{path: upload.path, filename: upload.filename, content_type: upload.content_type}
  end
end
