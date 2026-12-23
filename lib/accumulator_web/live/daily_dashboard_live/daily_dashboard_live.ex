defmodule AccumulatorWeb.DailyDashboardLive do
  use AccumulatorWeb, :live_view

  alias Accumulator.Stats
  alias AccumulatorWeb.DashboardLive.SampleData
  alias Phoenix.LiveView.AsyncResult

  @impl true
  def mount(_params, _session, socket) do
    default_stat = "main"

    {:ok,
     socket
     |> assign(page_title: "Daily Dashboard")
     |> assign(stat_name: default_stat)
     |> assign(:stats, AsyncResult.loading())
     |> assign(:sample?, false)
     |> start_async(:load_stats, fn ->
       main = Stats.get_main_data()
       blogs = Stats.get_all_blogs_data()
       stats = Stats.get_daily_stats_for_last_n_days(default_stat, 30)

       if SampleData.enabled?() && is_nil(main) && blogs == [] && stats == [] do
         {SampleData.overview(), SampleData.daily(default_stat)}
       else
         {%{main: main || %{views: 0}, blogs: blogs, sample?: false}, stats}
       end
     end)
     |> assign(chart: build_chart())}
  end

  @impl true
  def handle_async(:load_stats, {:ok, {overview, stats}}, socket) do
    %{chart: chart} = socket.assigns
    view_stats = Enum.map(stats, fn s -> [s.date, s.views] end)

    {:noreply,
     socket
     |> assign(:stats, AsyncResult.ok(stats))
     |> assign(sample?: overview.sample?, all_stats: overview)
     |> LiveCharts.push_update(chart.id, [%{name: "Visitors", data: view_stats}])}
  end

  @impl true
  def handle_event("select:" <> slug, _params, socket) do
    %{chart: chart} = socket.assigns

    stats =
      if socket.assigns.sample?,
        do: SampleData.daily(slug),
        else: Stats.get_daily_stats_for_last_n_days(slug, 30)

    chart_data =
      if slug == "main" do
        [%{name: "Visitors", data: Enum.map(stats, fn s -> [s.date, s.views] end)}]
      else
        [
          %{name: "Views", data: Enum.map(stats, fn s -> [s.date, s.views] end)},
          %{name: "Likes", data: Enum.map(stats, fn s -> [s.date, s.likes] end)}
        ]
      end

    {:noreply,
     socket
     |> assign(stat_name: slug)
     |> assign(stats: AsyncResult.ok(stats))
     |> LiveCharts.push_update(chart.id, chart_data)}
  end

  defp build_chart() do
    font = "Departure Mono, monospace"
    labels = %{style: %{colors: "#ffffff", fontFamily: font}}

    LiveCharts.build(%{
      type: :area,
      series: [],
      options: %{
        colors: ["#71e1bd", "#e999c9"],
        xaxis: %{type: "datetime", labels: labels, tooltip: %{style: %{fontFamily: font}}},
        yaxis: %{min: 0, labels: labels},
        chart: %{
          fontFamily: font,
          animations: %{enabled: true, easing: "linear"},
          zoom: %{enabled: false},
          toolbar: %{show: false}
        },
        dataLabels: %{
          enabled: false
        },
        stroke: %{curve: "stepline", width: 2},
        grid: %{borderColor: "#37373f"},
        tooltip: %{
          style: %{fontFamily: font},
          theme: "dark"
        }
      }
    })
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.back navigate={~p"/dashboard"}>Dashboard</.back>
      <.header class="mb-4" h1_class="text-xl">
        Daily stats
      </.header>
      <span :if={@sample?} class="sample-label">Sample data</span>
      <.async_result :let={stats} assign={@stats}>
        <:loading>Loading stats...</:loading>
        <:failed :let={_failure}>there was an error loading the stats</:failed>
        <div class="my-6">
          <LiveCharts.chart :if={stats != []} chart={@chart} />
          <p :if={stats == []} class="empty-state">No visits in the last 30 days.</p>
        </div>
        <div id="stats" class="mt-6">
          <h2 class="section-title">Page stats</h2>
          <ul>
            <li>
              <button
                class="stat-row"
                phx-click="select:main"
                aria-pressed={to_string(@stat_name == "main")}
              >
                Visitors <span class="muted">Views: {@all_stats.main.views}</span>
              </button>
            </li>
            <li :for={stat <- @all_stats.blogs}>
              <button
                class="stat-row"
                phx-click={"select:#{stat.slug}"}
                aria-pressed={to_string(@stat_name == stat.slug)}
              >
                <span class="truncate">{stat.slug}</span>
                <span class="flex items-center gap-3 muted">
                  <span>Views: {stat.views}</span>
                  <span>Likes: {stat.likes}</span>
                </span>
              </button>
            </li>
          </ul>
        </div>
      </.async_result>
    </div>
    """
  end
end
