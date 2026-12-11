defmodule AccumulatorWeb.CLI.BinControllerTest do
  use AccumulatorWeb.ConnCase, async: false

  import Accumulator.AuthFixtures
  import AccumulatorWeb.CLICase

  alias Accumulator.Pastes

  @moduletag :tmp_dir

  setup %{conn: conn, tmp_dir: tmp_dir} do
    use_upload_dir(tmp_dir)
    user = user_fixture()
    %{conn: authenticate(conn, api_token_fixture(user))}
  end

  defp paste_fixture(attrs \\ %{}, uploads \\ []) do
    attrs =
      Map.merge(
        %{"title" => "Title", "content" => "Content", "time_duration" => 1, "time_type" => "day"},
        attrs
      )

    {:ok, paste} = Pastes.create_paste_with_files(attrs, uploads)
    paste
  end

  describe "GET /api/cli/bin" do
    test "lists pastes", %{conn: conn, tmp_dir: tmp_dir} do
      upload = upload_fixture(tmp_dir, "a.txt", "a")
      paste = paste_fixture(%{}, [Map.from_struct(upload)])

      assert [item] = json_response(get(conn, ~p"/api/cli/bin"), 200)
      assert item["id"] == paste.id
      assert item["title"] == "Title"
      assert item["file_count"] == 1
      assert item["expire_at"]
    end

    test "returns 401 without a token" do
      assert json_response(get(build_conn(), ~p"/api/cli/bin"), 401)
    end
  end

  describe "GET /api/cli/bin/:id" do
    test "shows a paste with absolute file urls", %{conn: conn, tmp_dir: tmp_dir} do
      upload = upload_fixture(tmp_dir, "my notes.txt", "a")
      paste = paste_fixture(%{}, [Map.from_struct(upload)])

      body = json_response(get(conn, ~p"/api/cli/bin/#{paste.id}"), 200)

      assert body["content"] == "Content"
      assert [%{"name" => "my notes.txt", "type" => "text/plain", "url" => url}] = body["files"]
      dir = Path.basename(paste.storage_directory)
      assert url == AccumulatorWeb.Endpoint.static_url() <> "/uploads/#{dir}/my%20notes.txt"
    end

    test "returns 404 for unknown and invalid ids", %{conn: conn} do
      assert json_response(get(conn, ~p"/api/cli/bin/0"), 404) == %{"error" => "not found"}
      assert json_response(get(conn, ~p"/api/cli/bin/abc"), 404)
    end

    test "returns 401 without a token" do
      assert json_response(get(build_conn(), ~p"/api/cli/bin/1"), 401)
    end
  end

  describe "POST /api/cli/bin" do
    test "creates a paste with files", %{conn: conn, tmp_dir: tmp_dir} do
      files = [upload_fixture(tmp_dir, "a.txt", "aaa"), upload_fixture(tmp_dir, "b.txt", "bbb")]

      params = %{"title" => "T", "content" => "C", "expire" => "2h", "files" => files}
      body = json_response(post(conn, ~p"/api/cli/bin", params), 201)

      assert body["title"] == "T"
      assert Enum.map(body["files"], & &1["name"]) |> Enum.sort() == ["a.txt", "b.txt"]

      {:ok, expire_at, 0} = DateTime.from_iso8601(body["expire_at"])
      assert abs(DateTime.diff(expire_at, DateTime.add(DateTime.utc_now(), 2, :hour))) <= 2
    end

    test "defaults the expiry to one day", %{conn: conn} do
      body = json_response(post(conn, ~p"/api/cli/bin", %{"title" => "T", "content" => "C"}), 201)

      {:ok, expire_at, 0} = DateTime.from_iso8601(body["expire_at"])
      assert abs(DateTime.diff(expire_at, DateTime.add(DateTime.utc_now(), 1, :day))) <= 2
    end

    test "returns 422 with details for a missing title", %{conn: conn} do
      body = json_response(post(conn, ~p"/api/cli/bin", %{"content" => "C"}), 422)
      assert body["details"] == %{"title" => ["can't be blank"]}
    end

    test "returns 422 for a bad expire", %{conn: conn} do
      params = %{"title" => "T", "content" => "C", "expire" => "1w"}
      body = json_response(post(conn, ~p"/api/cli/bin", params), 422)
      assert body["error"] =~ "expire"
    end

    test "returns 422 for more than 20 files", %{conn: conn, tmp_dir: tmp_dir} do
      files = for i <- 1..21, do: upload_fixture(tmp_dir, "#{i}.txt", "x")
      params = %{"title" => "T", "content" => "C", "files" => files}
      assert json_response(post(conn, ~p"/api/cli/bin", params), 422)
    end

    test "returns 401 without a token" do
      assert json_response(post(build_conn(), ~p"/api/cli/bin", %{}), 401)
    end
  end

  describe "PATCH /api/cli/bin/:id" do
    test "updates only the given fields", %{conn: conn} do
      paste = paste_fixture()

      body = json_response(patch(conn, ~p"/api/cli/bin/#{paste.id}", %{"title" => "New"}), 200)

      assert body["title"] == "New"
      assert body["content"] == "Content"
      assert body["expire_at"] == DateTime.to_iso8601(paste.expire_at)
    end

    test "extends the expiry from the current one", %{conn: conn} do
      paste = paste_fixture()

      body = json_response(patch(conn, ~p"/api/cli/bin/#{paste.id}", %{"expire" => "3h"}), 200)

      {:ok, expire_at, 0} = DateTime.from_iso8601(body["expire_at"])
      assert DateTime.diff(expire_at, paste.expire_at, :hour) == 3
    end

    test "returns 422 for invalid input", %{conn: conn} do
      paste = paste_fixture()

      assert json_response(patch(conn, ~p"/api/cli/bin/#{paste.id}", %{"title" => ""}), 422)
      assert json_response(patch(conn, ~p"/api/cli/bin/#{paste.id}", %{"expire" => "0d"}), 422)
    end

    test "returns 404 for an unknown id", %{conn: conn} do
      assert json_response(patch(conn, ~p"/api/cli/bin/0", %{"title" => "New"}), 404)
    end

    test "returns 401 without a token" do
      assert json_response(patch(build_conn(), ~p"/api/cli/bin/1", %{}), 401)
    end
  end

  describe "DELETE /api/cli/bin/:id" do
    test "deletes the paste and its files", %{conn: conn, tmp_dir: tmp_dir} do
      upload = upload_fixture(tmp_dir, "a.txt", "a")
      paste = paste_fixture(%{}, [Map.from_struct(upload)])

      assert response(delete(conn, ~p"/api/cli/bin/#{paste.id}"), 204)
      assert Pastes.get_paste(paste.id) == nil
      refute File.exists?(paste.storage_directory)
    end

    test "returns 404 for an unknown id", %{conn: conn} do
      assert json_response(delete(conn, ~p"/api/cli/bin/0"), 404)
    end

    test "returns 401 without a token" do
      assert json_response(delete(build_conn(), ~p"/api/cli/bin/1"), 401)
    end
  end
end
