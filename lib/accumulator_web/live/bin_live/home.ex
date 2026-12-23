defmodule AccumulatorWeb.BinLive.Home do
  use AccumulatorWeb, :live_view

  alias Accumulator.Pastes
  alias Accumulator.PubSub.Messages.Paste, as: PasteMsg

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <h1 class="mb-3">LiveBin</h1>

      <.link class="route-link" navigate={~p"/bin/create"}>
        <Heroicons.plus class="h-4" /> New paste
      </.link>

      <%= case @pastes do %>
        <% nil -> %>
          <div>Loading...</div>
        <% [] -> %>
          <p class="empty-state">No pastes yet.</p>
        <% pastes -> %>
          <.link :for={paste <- pastes} class="list-row block" navigate={~p"/bin/#{paste.id}/show"}>
            <div>{paste.title}</div>
            <div class="muted text-sm mt-1">
              Expires <.local_time id={"paste-expire-time-#{paste.id}"} date={paste.expire_at} />
            </div>
          </.link>
      <% end %>
    </div>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    pastes =
      if connected?(socket) do
        Pastes.subscribe()
        Pastes.get_all_pastes()
      end

    {:ok, assign(socket, page_title: "LiveBin", pastes: pastes)}
  end

  @impl true
  def handle_info(%PasteMsg.Created{}, socket) do
    {:noreply, assign(socket, pastes: Pastes.get_all_pastes())}
  end

  @impl true
  def handle_info(%PasteMsg.Deleted{}, socket) do
    {:noreply, assign(socket, pastes: Pastes.get_all_pastes())}
  end
end
