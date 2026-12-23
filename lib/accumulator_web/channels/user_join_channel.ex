defmodule AccumulatorWeb.UserJoinChannel do
  use Phoenix.Channel

  alias Accumulator.Stats
  alias AccumulatorWeb.Presence
  alias PubSubContract.Bus
  alias Accumulator.PubSub.Messages.Local.CountUpdate

  @pubsub Accumulator.PubSub

  @impl true
  def join(_room_id, _params, socket) do
    send(self(), :after_join)
    {:ok, socket}
  end

  @impl true
  @spec handle_info(:after_join, Phoenix.Socket.t()) :: {:noreply, Phoenix.Socket.t()}
  def handle_info(:after_join, socket) do
    {:ok, _} = Presence.track(socket, "user-join", %{})
    push(socket, "presence_state", Presence.list(socket))

    main_stats = Stats.increment_main_view_count()
    broadcast!(socket, "view-count", %{count: main_stats.views})

    Bus.publish_from(@pubsub, self(), CountUpdate.new!(event: :main_page_view_count))

    {:noreply, socket}
  end
end
