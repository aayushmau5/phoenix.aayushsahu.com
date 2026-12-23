defmodule AccumulatorWeb.DashboardLive.SampleData do
  @moduledoc "Read-only examples for empty local dashboards."

  def enabled?, do: Application.get_env(:accumulator, :dashboard_samples, false)

  def overview do
    blogs =
      for {slug, views, likes, comments, readers} <- [
            {"nextjs-phoenix-channels", 5238, 164, 24, 4},
            {"building-a-pastebin", 3741, 112, 16, 2},
            {"a-tour-of-liveview", 2823, 97, 13, 1},
            {"elixir-pattern-matching", 2510, 81, 15, 0},
            {"postgres-full-text-search", 1942, 69, 9, 2},
            {"my-terminal-setup", 1821, 65, 8, 0},
            {"deploying-phoenix", 1480, 43, 6, 1},
            {"notes-on-genservers", 1227, 35, 5, 0},
            {"websockets-in-elixir", 986, 26, 4, 1},
            {"building-a-photo-gallery", 842, 20, 3, 0}
          ] do
        %{
          slug: "blog:" <> slug,
          views: views,
          likes: likes,
          comments: comments,
          current_viewing: readers
        }
      end

    %{main: %{views: 38420}, battleship: 4296, viewing: 14, blogs: blogs, sample?: true}
  end

  def daily(slug) do
    data = overview()
    page = if slug == "main", do: data.main, else: Enum.find(data.blogs, &(&1.slug == slug))
    today = Date.utc_today()

    for offset <- 29..0//-1, page != nil do
      weight = 3 + :erlang.phash2({slug, offset}, 12)

      %{
        date: Date.add(today, -offset),
        views: div(page.views * weight, 1000),
        likes: div(Map.get(page, :likes, 0) * weight, 750)
      }
    end
  end

  def devices do
    for {browser, os, device, count} <- [
          {"Chrome", "Windows", "Desktop", 10140},
          {"Safari", "iOS", "Mobile", 8612},
          {"Chrome", "Android", "Mobile", 7048},
          {"Firefox", "Linux", "Desktop", 4180},
          {"Safari", "macOS", "Desktop", 3760},
          {"Edge", "Windows", "Desktop", 2650},
          {"Safari", "iPadOS", "Tablet", 1280},
          {"Firefox", "Android", "Mobile", 750}
        ] do
      %{browser: browser, os: os, device: device, count: count}
    end
  end
end
