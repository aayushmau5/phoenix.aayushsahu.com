defmodule Accumulator.PastesTest do
  use Accumulator.DataCase, async: false

  alias Accumulator.Pastes

  @moduletag :tmp_dir

  setup %{tmp_dir: tmp_dir} do
    previous = Application.fetch_env!(:accumulator, :upload_dir)
    Application.put_env(:accumulator, :upload_dir, tmp_dir)
    on_exit(fn -> Application.put_env(:accumulator, :upload_dir, previous) end)
    :ok
  end

  defp upload(tmp_dir, filename, contents) do
    path = Path.join(tmp_dir, "source-#{System.unique_integer([:positive])}")
    File.write!(path, contents)
    %{path: path, filename: filename, content_type: "text/plain"}
  end

  defp attrs(overrides \\ %{}) do
    Map.merge(
      %{
        "title" => "Title",
        "content" => "Content",
        "time_duration" => "2",
        "time_type" => "hour"
      },
      overrides
    )
  end

  describe "create_paste_with_files/2" do
    test "creates a paste without files or a storage directory", %{tmp_dir: tmp_dir} do
      assert {:ok, paste} = Pastes.create_paste_with_files(attrs(), [])

      assert paste.files == []
      assert paste.storage_directory == nil
      assert File.ls!(tmp_dir) == []

      expected = DateTime.add(DateTime.utc_now(), 2, :hour)
      assert abs(DateTime.diff(paste.expire_at, expected)) <= 2
    end

    test "copies files into a storage directory", %{tmp_dir: tmp_dir} do
      file = upload(tmp_dir, "notes file.txt", "hello")

      assert {:ok, paste} = Pastes.create_paste_with_files(attrs(), [file])

      assert [stored] = paste.files
      assert stored.name == "notes file.txt"
      assert stored.type == "text/plain"
      assert File.read!(stored.storage_path) == "hello"
      assert Path.dirname(stored.storage_path) == paste.storage_directory
      dir_name = Path.basename(paste.storage_directory)
      assert stored.access_path == "/uploads/#{dir_name}/notes file.txt"
    end

    test "removes the storage directory when the insert fails", %{tmp_dir: tmp_dir} do
      file = upload(tmp_dir, "a.txt", "hello")

      assert {:error, changeset} =
               Pastes.create_paste_with_files(attrs(%{"title" => ""}), [file])

      assert %{title: ["can't be blank"]} = errors_on(changeset)
      assert File.ls!(tmp_dir) == [Path.basename(file.path)]
    end

    test "rejects an unknown time unit" do
      assert {:error, changeset} =
               Pastes.create_paste_with_files(attrs(%{"time_type" => "week"}), [])

      assert %{time_type: ["is invalid"]} = errors_on(changeset)
    end
  end

  describe "update_paste/2" do
    test "extends the expiry from the current one" do
      {:ok, paste} = Pastes.create_paste_with_files(attrs(), [])

      assert {:ok, updated} =
               Pastes.update_paste(paste, %{
                 "title" => "New",
                 "time_duration" => 1,
                 "time_type" => "day"
               })

      assert updated.title == "New"
      assert updated.content == "Content"
      assert DateTime.diff(updated.expire_at, paste.expire_at, :hour) == 24
    end
  end

  describe "parse_expire/1" do
    test "parses minutes, hours and days" do
      assert Pastes.parse_expire("30m") == {:ok, {30, :minute}}
      assert Pastes.parse_expire("12h") == {:ok, {12, :hour}}
      assert Pastes.parse_expire("7d") == {:ok, {7, :day}}
    end

    test "rejects invalid values" do
      for value <- ["", "0d", "-1d", "1w", "d", "1.5h", " 1d", "1d ", "01d", nil, 5] do
        assert Pastes.parse_expire(value) == :error, "expected #{inspect(value)} to be invalid"
      end
    end
  end

  describe "expiration_time/3" do
    test "adds the duration and truncates to the second" do
      from = ~U[2026-01-01 00:00:00.123456Z]
      assert Pastes.expiration_time(90, :minute, from) == ~U[2026-01-01 01:30:00Z]
      assert Pastes.expiration_time(2, "day", from) == ~U[2026-01-03 00:00:00Z]
    end
  end
end
