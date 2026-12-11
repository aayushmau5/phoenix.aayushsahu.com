defmodule AccumulatorWeb.CLI.BinJSON do
  alias Accumulator.Pastes.Paste

  def index(%{pastes: pastes}) do
    Enum.map(pastes, &summary/1)
  end

  def show(%{paste: paste}) do
    detail(paste)
  end

  defp summary(%Paste{} = paste) do
    %{
      id: paste.id,
      title: paste.title,
      expire_at: paste.expire_at,
      file_count: length(paste.files)
    }
  end

  defp detail(%Paste{} = paste) do
    %{
      id: paste.id,
      title: paste.title,
      content: paste.content,
      expire_at: paste.expire_at,
      files: Enum.map(paste.files, &file/1)
    }
  end

  defp file(file) do
    %{
      name: file.name,
      type: file.type,
      url: AccumulatorWeb.Endpoint.static_url() <> encode_path(file.access_path)
    }
  end

  defp encode_path(path) do
    path
    |> String.split("/")
    |> Enum.map_join("/", &URI.encode(&1, fn char -> URI.char_unreserved?(char) end))
  end
end
