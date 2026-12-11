defmodule AccumulatorWeb.CLI.PhotoControllerTest do
  use AccumulatorWeb.ConnCase, async: false

  import Accumulator.AuthFixtures
  import AccumulatorWeb.CLICase

  alias Accumulator.Photos

  @moduletag :tmp_dir

  setup %{conn: conn, tmp_dir: tmp_dir} do
    use_upload_dir(tmp_dir)
    user = user_fixture()
    %{conn: authenticate(conn, api_token_fixture(user))}
  end

  defp image_upload(tmp_dir, filename \\ "photo.png") do
    path = Path.join(tmp_dir, "source-#{System.unique_integer([:positive])}.png")
    {:ok, image} = Image.new(40, 30, color: :red)
    {:ok, _image} = Image.write(image, path)
    %Plug.Upload{path: path, filename: filename, content_type: "image/png"}
  end

  defp photo_fixture(tmp_dir) do
    {:ok, photo} = Photos.create_photo(image_upload(tmp_dir).path, %{"caption" => "Cap"})
    photo
  end

  describe "GET /api/cli/photos" do
    test "lists photos", %{conn: conn, tmp_dir: tmp_dir} do
      photo = photo_fixture(tmp_dir)

      assert [item] = json_response(get(conn, ~p"/api/cli/photos"), 200)
      assert item["id"] == photo.id
      assert item["caption"] == "Cap"
      assert item["width"] == 40
      assert item["height"] == 30
    end

    test "returns 401 without a token" do
      assert json_response(get(build_conn(), ~p"/api/cli/photos"), 401)
    end
  end

  describe "POST /api/cli/photos" do
    test "uploads a photo with details", %{conn: conn, tmp_dir: tmp_dir} do
      params = %{"file" => image_upload(tmp_dir), "caption" => "Hi", "place" => "Home"}
      body = json_response(post(conn, ~p"/api/cli/photos", params), 201)

      assert body["caption"] == "Hi"
      assert body["place"] == "Home"
      assert File.exists?(Path.join([tmp_dir, "photos", to_string(body["id"]), "full.webp"]))
    end

    test "returns 422 for an unsupported type", %{conn: conn, tmp_dir: tmp_dir} do
      params = %{"file" => upload_fixture(tmp_dir, "notes.txt", "hello")}
      body = json_response(post(conn, ~p"/api/cli/photos", params), 422)
      assert body["error"] =~ ".jpg"
    end

    test "returns 422 for a file that is not an image", %{conn: conn, tmp_dir: tmp_dir} do
      params = %{"file" => upload_fixture(tmp_dir, "fake.jpg", "not an image")}
      assert json_response(post(conn, ~p"/api/cli/photos", params), 422)
    end

    test "returns 422 without a file", %{conn: conn} do
      assert json_response(post(conn, ~p"/api/cli/photos", %{}), 422)
    end

    test "returns 401 without a token" do
      assert json_response(post(build_conn(), ~p"/api/cli/photos", %{}), 401)
    end
  end

  describe "PATCH /api/cli/photos/:id" do
    test "updates only the given fields", %{conn: conn, tmp_dir: tmp_dir} do
      photo = photo_fixture(tmp_dir)

      body =
        json_response(patch(conn, ~p"/api/cli/photos/#{photo.id}", %{"place" => "Hill"}), 200)

      assert body["place"] == "Hill"
      assert body["caption"] == "Cap"
    end

    test "returns 422 for invalid input", %{conn: conn, tmp_dir: tmp_dir} do
      photo = photo_fixture(tmp_dir)
      params = %{"place" => String.duplicate("a", 101)}

      body = json_response(patch(conn, ~p"/api/cli/photos/#{photo.id}", params), 422)
      assert %{"place" => [_]} = body["details"]
    end

    test "returns 404 for an unknown id", %{conn: conn} do
      assert json_response(patch(conn, ~p"/api/cli/photos/0", %{"place" => "x"}), 404)
    end

    test "returns 401 without a token" do
      assert json_response(patch(build_conn(), ~p"/api/cli/photos/1", %{}), 401)
    end
  end

  describe "DELETE /api/cli/photos/:id" do
    test "deletes the photo and its files", %{conn: conn, tmp_dir: tmp_dir} do
      photo = photo_fixture(tmp_dir)

      assert response(delete(conn, ~p"/api/cli/photos/#{photo.id}"), 204)
      assert Photos.get_photo(photo.id) == nil
      refute File.exists?(Photos.photo_dir(photo))
    end

    test "returns 404 for an unknown id", %{conn: conn} do
      assert json_response(delete(conn, ~p"/api/cli/photos/0"), 404)
    end

    test "returns 401 without a token" do
      assert json_response(delete(build_conn(), ~p"/api/cli/photos/1"), 401)
    end
  end
end
