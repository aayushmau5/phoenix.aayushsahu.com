defmodule AccumulatorWeb.CLI.PhotoJSON do
  alias Accumulator.Photos.Photo

  def index(%{photos: photos}) do
    Enum.map(photos, &data/1)
  end

  def show(%{photo: photo}) do
    data(photo)
  end

  defp data(%Photo{} = photo) do
    %{
      id: photo.id,
      caption: photo.caption,
      place: photo.place,
      taken_at: photo.taken_at,
      width: photo.width,
      height: photo.height
    }
  end
end
