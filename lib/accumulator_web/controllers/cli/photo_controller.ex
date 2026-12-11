defmodule AccumulatorWeb.CLI.PhotoController do
  use AccumulatorWeb, :controller

  alias Accumulator.Photos

  action_fallback AccumulatorWeb.CLI.FallbackController

  @max_file_size 30_000_000
  @extensions ~w(.jpg .jpeg .png .webp)

  def index(conn, _params) do
    render(conn, :index, photos: Photos.list_photos())
  end

  def create(conn, %{"file" => %Plug.Upload{} = upload} = params) do
    with :ok <- validate_upload(upload),
         {:ok, photo} <- create_photo(upload, details(params)) do
      conn
      |> put_status(:created)
      |> render(:show, photo: photo)
    end
  end

  def create(_conn, _params), do: {:error, 422, "file is required"}

  def update(conn, %{"id" => id} = params) do
    with {:ok, photo} <- fetch_photo(id),
         {:ok, photo} <- Photos.update_photo_details(photo, details(params)) do
      render(conn, :show, photo: photo)
    end
  end

  def delete(conn, %{"id" => id}) do
    with {:ok, photo} <- fetch_photo(id),
         {:ok, _photo} <- Photos.delete_photo(photo) do
      send_resp(conn, :no_content, "")
    end
  end

  defp fetch_photo(id) do
    with {id, ""} <- Integer.parse(id),
         %Photos.Photo{} = photo <- Photos.get_photo(id) do
      {:ok, photo}
    else
      _ -> {:error, :not_found}
    end
  end

  defp details(params), do: Map.take(params, ["caption", "place"])

  defp validate_upload(%Plug.Upload{filename: filename, path: path}) do
    cond do
      String.downcase(Path.extname(filename)) not in @extensions ->
        {:error, 422, "photo must be one of #{Enum.join(@extensions, ", ")}"}

      File.stat!(path).size > @max_file_size ->
        {:error, 413, "#{filename} is larger than 30 MB"}

      true ->
        :ok
    end
  end

  defp create_photo(upload, attrs) do
    case Photos.create_photo(upload.path, attrs) do
      {:ok, photo} -> {:ok, photo}
      {:error, %Ecto.Changeset{} = changeset} -> {:error, changeset}
      {:error, _reason} -> {:error, 422, "could not process #{upload.filename}"}
    end
  end
end
