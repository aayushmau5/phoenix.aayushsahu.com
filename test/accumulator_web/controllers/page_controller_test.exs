defmodule AccumulatorWeb.PageControllerTest do
  use AccumulatorWeb.ConnCase
  import Phoenix.LiveViewTest

  test "home shows the introduction and public links", %{conn: conn} do
    html = conn |> get(~p"/") |> html_response(200) |> Floki.parse_document!()
    assert Floki.find(html, "a.wordmark[href='/']") |> Floki.text() == "Accumulator"
    assert Floki.find(html, "h1") |> Floki.text() == "Hi!"
    assert Floki.find(html, "main h1 + p") |> Floki.text() == "Welcome"
    assert [_] = Floki.find(html, ".nav-shortcuts a[href='/notes/public/default']")
    assert [] = Floki.find(html, "#navbar a[href='/sessions']")

    assert [_] =
             Floki.find(
               html,
               "main a[href='https://github.com/aayushmau5/phoenix.aayushsahu.com']"
             )

    assert [] = Floki.find(html, "main button, main input, main svg")
  end

  test "empty dashboards preview sortable samples without writing stats", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/dashboard")
    assert has_element?(view, ".sample-label")
    assert has_element?(view, "#blogs_data", "nextjs-phoenix-channels")
    view |> element("button[phx-click='sort:views']") |> render_click()
    assert has_element?(view, "#blogs_data tr:first-child", "building-a-photo-gallery")
    assert Accumulator.Stats.get_main_data() == nil
    assert Accumulator.Stats.get_all_blogs_data() == []
  end

  test "sample data yields to actual traffic", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/dashboard")
    Accumulator.Stats.increment_main_view_count()
    send(view.pid, %Accumulator.PubSub.Messages.Local.SiteVisit{})
    refute has_element?(view, ".sample-label")
    assert has_element?(view, ".readouts dd", "1")
    refute has_element?(view, "#blogs_data")
  end

  test "daily and device reports support preview data", %{conn: conn} do
    {:ok, daily, _} = live(conn, ~p"/daily-dashboard")
    assert render_async(daily) =~ "Sample data"
    assert render_click(daily, "select:blog:nextjs-phoenix-channels") =~ "nextjs-phoenix-channels"
    {:ok, devices, _} = live(conn, ~p"/devices")
    assert render_async(devices) =~ "Sample data"
    assert has_element?(devices, "table", "Firefox")
  end

  test "retired routes are no longer served" do
    for path <- ["/2026", "/spotify"] do
      assert Phoenix.Router.route_info(AccumulatorWeb.Router, "GET", path, "localhost") == :error
    end
  end
end
