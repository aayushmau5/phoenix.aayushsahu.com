defmodule AccumulatorWeb.DashboardLive do
  use AccumulatorWeb, :live_view

  alias Accumulator.{Stats, Comments}
  alias AccumulatorWeb.DashboardLive.SampleData
  alias PubSubContract.Bus
  alias EhaPubsubMessages.Presence
  alias Accumulator.PubSub.Messages.Local

  @impl true
  def mount(_params, _session, socket) do
    socket =
      if connected?(socket) do
        # Subscribe to presence updates from EventHorizon
        Bus.subscribe(EventHorizon.PubSub, Presence.SitePresence.topic())
        Bus.subscribe(EventHorizon.PubSub, Presence.BlogPresence.topic())

        # Subscribe to local updates
        Bus.subscribe(Accumulator.PubSub, Local.SiteVisit.topic())

        # Request current presence counts from remote nodes
        Bus.publish(EventHorizon.PubSub, Presence.PresenceRequest.new!(type: :site))
        Bus.publish(EventHorizon.PubSub, Presence.PresenceRequest.new!(type: :blog))

        overview = overview()

        assign(socket,
          total_page_views: overview.main.views,
          current_viewing: overview.viewing,
          blog_presence: %{},
          sample?: overview.sample?,
          blogs_data: sort_blog_data(overview.blogs, "views", "desc"),
          battleship: overview.battleship
        )
      else
        assign(socket,
          sample?: false,
          total_page_views: 0,
          blogs_data: [],
          current_viewing: 0,
          blog_presence: %{},
          battleship: 0
        )
      end

    {:ok,
     socket
     |> assign(page_title: "Dashboard", sort_key: "views", sort_order: "desc")}
  end

  defp overview do
    main = Stats.get_main_data()
    battleship = Stats.get_blog_data("battleship")
    blogs = generate_blog_data(%{})

    if SampleData.enabled?() && is_nil(main) && is_nil(battleship) && blogs == [] do
      SampleData.overview()
    else
      %{
        main: main || %{views: 0},
        battleship: (battleship || %{views: 0}).views,
        blogs: blogs,
        viewing: 0,
        sample?: false
      }
    end
  end

  @impl true
  def handle_event("sort:" <> sort_key, _, socket)
      when sort_key in ~w(slug views likes comments current_viewing),
      do: {:noreply, handle_sort_data_change(socket, sort_key)}

  # Handle site presence updates from EventHorizon
  @impl true
  def handle_info(event, %{assigns: %{sample?: true}} = socket)
      when is_struct(event, Local.SiteVisit) or is_struct(event, Local.BlogVisit) do
    data = overview()

    {:noreply,
     assign(socket,
       sample?: data.sample?,
       total_page_views: data.main.views,
       battleship: data.battleship,
       current_viewing: data.viewing,
       blogs_data: sort_blog_data(data.blogs, socket.assigns.sort_key, socket.assigns.sort_order)
     )}
  end

  def handle_info(_, %{assigns: %{sample?: true}} = socket), do: {:noreply, socket}

  def handle_info(%Presence.SitePresence{count: count}, socket) do
    {:noreply, assign(socket, current_viewing: count)}
  end

  # Handle blog presence updates from EventHorizon
  def handle_info(%Presence.BlogPresence{slug: slug, count: count}, socket) do
    blog_presence = Map.put(socket.assigns.blog_presence, "blog:#{slug}", count)
    blogs_data = generate_blog_data(blog_presence)

    {:noreply,
     assign(socket,
       blog_presence: blog_presence,
       blogs_data: sort_blog_data(blogs_data, socket.assigns.sort_key, socket.assigns.sort_order)
     )}
  end

  def handle_info(%Local.SiteVisit{}, socket) do
    main_stats = Stats.get_main_data() || %{views: 0}
    {:noreply, assign(socket, total_page_views: main_stats.views)}
  end

  def handle_info(%Local.BlogVisit{}, socket) do
    blogs_data = generate_blog_data(socket.assigns.blog_presence)

    {:noreply,
     assign(socket,
       blogs_data: sort_blog_data(blogs_data, socket.assigns.sort_key, socket.assigns.sort_order)
     )}
  end

  def handle_info(_msg, socket), do: {:noreply, socket}

  defp generate_blog_data(blog_presence) do
    Stats.get_all_blogs_data() |> insert_presence_count(blog_presence)
  end

  defp insert_presence_count(blogs, blog_presence) do
    Enum.map(blogs, fn blog ->
      # blog.slug already has "blog:" prefix, and blog_presence keys also have "blog:" prefix
      presence_count = Map.get(blog_presence, blog.slug, 0)
      # Comments use slug without "blog:" prefix
      blog_slug = String.replace_prefix(blog.slug, "blog:", "")
      comment_count = Comments.count_comments(blog_slug)

      blog
      |> Stats.update_current_viewing_value(presence_count)
      |> Map.put(:comments, comment_count)
    end)
  end

  defp handle_sort_data_change(socket, sort_key_to_match) do
    case socket.assigns do
      %{sort_key: ^sort_key_to_match, sort_order: "asc"} = _ ->
        assign(socket,
          sort_order: "desc",
          blogs_data: sort_blog_data(socket.assigns.blogs_data, sort_key_to_match, "desc")
        )

      %{sort_key: ^sort_key_to_match, sort_order: "desc"} = _ ->
        assign(socket,
          sort_order: "asc",
          blogs_data: sort_blog_data(socket.assigns.blogs_data, sort_key_to_match, "asc")
        )

      _ ->
        assign(socket,
          sort_key: sort_key_to_match,
          sort_order: "asc",
          blogs_data: sort_blog_data(socket.assigns.blogs_data, sort_key_to_match, "asc")
        )
    end
  end

  defp sort_blog_data(data, sort_key, sort_order) do
    sort_key = String.to_existing_atom(sort_key)

    if sort_order == "asc" do
      Enum.sort(data, &(Map.get(&1, sort_key) <= Map.get(&2, sort_key)))
    else
      Enum.sort(data, &(Map.get(&1, sort_key) >= Map.get(&2, sort_key)))
    end
  end
end
