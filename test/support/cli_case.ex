defmodule AccumulatorWeb.CLICase do
  @moduledoc """
  Helpers for CLI API controller tests.
  """

  import Plug.Conn

  def authenticate(conn, token) do
    put_req_header(conn, "authorization", "Bearer #{token}")
  end

  def use_upload_dir(tmp_dir) do
    previous = Application.fetch_env!(:accumulator, :upload_dir)
    Application.put_env(:accumulator, :upload_dir, tmp_dir)
    ExUnit.Callbacks.on_exit(fn -> Application.put_env(:accumulator, :upload_dir, previous) end)
  end

  def upload_fixture(tmp_dir, filename, contents, content_type \\ "text/plain") do
    path = Path.join(tmp_dir, "upload-#{System.unique_integer([:positive])}")
    File.write!(path, contents)
    %Plug.Upload{path: path, filename: filename, content_type: content_type}
  end
end
