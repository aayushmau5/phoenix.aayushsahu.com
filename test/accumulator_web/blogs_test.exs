defmodule AccumulatorWeb.BlogsTest do
  use AccumulatorWeb.ConnCase, async: false

  import Phoenix.LiveViewTest,
    only: [live: 2, has_element?: 3, render_hook: 3, render: 1, render_click: 2]

  import Phoenix.ChannelTest
  alias Accumulator.{Auth, Blogs}
  alias AccumulatorWeb.{TUIChannel, TUISocket}

  test "drafts require web and socket authentication", %{conn: conn} do
    assert redirected_to(get(conn, ~p"/blogs")) == "/login"

    assert {:error, %{reason: "unauthorized"}} =
             socket(TUISocket, "anon", %{}) |> subscribe_and_join(TUIChannel, "events")
  end

  test "stale saves and repeated creates return the latest persisted draft" do
    {:ok, draft} = Blogs.create("Title", "Body")
    request = %{"id" => draft.id, "revision" => 1, "title" => "", "body" => "  "}
    assert {:ok, %{revision: 2, body: "  "} = latest} = Blogs.save(request)
    assert {:conflict, ^latest} = Blogs.save(%{request | "body" => "overwrite"})
    assert {:conflict, ^latest} = Blogs.save(%{request | "revision" => 0})
    assert ^latest = Blogs.get(draft.id)
    assert :error = Blogs.save(%{request | "id" => "bad-id"})
    assert :error = Blogs.save(%{request | "body" => nil})
  end

  test "Leaf page and authenticated TUI see each other's committed changes", %{conn: conn} do
    user = Accumulator.AuthFixtures.user_fixture()

    token =
      Auth.generate_user_session_token(user, %{
        ip_address: "127.0.0.1",
        location: nil,
        device_info: "test"
      })

    conn = init_test_session(conn, %{user_token: token})

    {:ok, _, channel} =
      socket(TUISocket, "phone", %{tui_authenticated: true})
      |> subscribe_and_join(TUIChannel, "events")

    id = Ecto.UUID.generate()
    data = %{"id" => id, "revision" => 0, "title" => "Phone", "body" => "> (card) Hello 🚆"}
    ref = Phoenix.ChannelTest.push(channel, "blogs", %{"action" => "save", "data" => data})
    assert_reply ref, :ok, %{payload: %{data: %{status: :ok, draft: %{revision: 1}}}}

    assert html_response(get(conn, ~p"/blogs"), 200) =~ "/assets/leaf.js"
    {:ok, index, _} = live(conn, ~p"/blogs")
    assert has_element?(index, "a", "Phone")
    {:ok, view, html} = live(conn, ~p"/blogs/#{id}")
    assert html =~ "blog-body-markdown-textarea"
    assert html =~ "(card) Hello 🚆"
    render_hook(view, "save", %{data | "revision" => 1, "body" => "**from web**"})
    assert_push "blog-changed", %{id: ^id, revision: 2}

    ref =
      Phoenix.ChannelTest.push(channel, "blogs", %{"action" => "get", "data" => %{"id" => id}})

    assert_reply ref, :ok, %{payload: %{data: %{body: "**from web**"}}}

    ref =
      Phoenix.ChannelTest.push(channel, "blogs", %{
        "action" => "save",
        "data" => %{data | "revision" => 2, "body" => "**mobile**"}
      })

    assert_reply ref, :ok, %{payload: %{data: %{status: :ok}}}
    assert render(view) =~ "**mobile**"
    render_hook(view, "save", %{data | "revision" => 1, "body" => "late edit"})
    assert Blogs.get(id).body == "**mobile**"
    assert render_click(view, "preview") =~ "<strong>mobile</strong>"
  end
end
