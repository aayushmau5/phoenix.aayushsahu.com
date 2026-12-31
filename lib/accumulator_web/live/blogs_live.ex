defmodule AccumulatorWeb.BlogsLive do
  use AccumulatorWeb, :live_view

  alias Accumulator.Blogs

  @impl true
  def mount(params, _session, socket) do
    if connected?(socket), do: Blogs.subscribe()
    socket = assign(socket, page_title: "Blogs", draft: nil, preview: false)

    case params do
      %{"id" => id} ->
        case Blogs.get(id) do
          nil -> {:ok, redirect(socket, to: ~p"/blogs")}
          draft -> {:ok, assign(socket, draft: draft, initial_body: draft.body)}
        end

      _ ->
        {:ok, assign(socket, drafts: Blogs.list())}
    end
  end

  @impl true
  def handle_event("new", _, socket) do
    {:ok, draft} = Blogs.create()
    {:noreply, push_navigate(socket, to: ~p"/blogs/#{draft.id}")}
  end

  def handle_event("preview", _, socket), do: {:noreply, update(socket, :preview, &(!&1))}

  def handle_event("save", %{"id" => id} = data, %{assigns: %{draft: %{id: id}}} = socket) do
    case Blogs.save(Map.take(data, ["id", "title", "body", "revision"])) do
      :error -> {:reply, %{status: :error}, socket}
      {status, draft} -> {:reply, %{status: status, draft: draft}, assign(socket, draft: draft)}
    end
  end

  def handle_event("copy", %{"title" => title, "body" => body}, socket) do
    case Blogs.create(title, body) do
      {:ok, draft} -> {:reply, %{url: ~p"/blogs/#{draft.id}"}, socket}
      :error -> {:reply, %{status: :error}, socket}
    end
  end

  @impl true
  # Toolbar commands can edit the Markdown without a native input event.
  # Read the current buffer in the browser, since this notification is debounced.
  def handle_info({:leaf_changed, _}, socket) do
    {:noreply, push_event(socket, "blog-input", %{})}
  end

  def handle_info({:blog_saved, _}, %{assigns: %{draft: nil}} = socket) do
    {:noreply, assign(socket, drafts: Blogs.list())}
  end

  def handle_info({:blog_saved, draft}, socket) do
    current = socket.assigns.draft

    if draft.id == current.id and draft.revision > current.revision do
      {:noreply, assign(socket, draft: draft)}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def render(%{draft: nil} = assigns) do
    ~H"""
    <div class="flex items-center justify-between">
      <h1>Blogs</h1>
      <button type="button" class="action" phx-click="new">
        <Heroicons.plus class="h-4" /> New draft
      </button>
    </div>
    <p class="page-subtitle">Private drafts</p>
    <p :if={@drafts == []} class="empty-state">
      Create a draft here or choose “Sync with Phoenix” from a draft’s menu in Bnana.
    </p>
    <.link
      :for={draft <- @drafts}
      navigate={~p"/blogs/#{draft.id}"}
      class="list-row flex items-center justify-between gap-4"
    >
      <span>{if String.trim(draft.title) == "", do: "Untitled draft", else: draft.title}</span>
      <time class="muted shrink-0 text-xs">{Calendar.strftime(draft.updated_at, "%d %b %Y")}</time>
    </.link>
    """
  end

  def render(assigns) do
    ~H"""
    <div class="mb-5 flex items-baseline justify-between">
      <a class="route-link" href={~p"/blogs"}>← Blogs</a>
      <button
        class="action action-secondary"
        type="button"
        phx-click="preview"
        aria-pressed={to_string(@preview)}
      >
        {if @preview, do: "Hide preview", else: "Show preview"}
      </button>
    </div>
    <div class={["grid gap-6", @preview && "md:grid-cols-2"]}>
      <section
        id="blog-editor"
        phx-hook="BlogEditor"
        data-draft={Jason.encode!(@draft)}
        class="min-w-0"
      >
        <div id="blog-controls" phx-update="ignore">
          <div class="flex justify-between">
            <label for="blog-title" class="field-label">Heading</label>
            <span id="blog-status" class="muted text-xs" role="status">Connecting…</span>
          </div>
          <div id="blog-conflict" class="dialog mb-4 p-3" hidden>
            <p class="mb-3">
              The same text changed elsewhere. Your edits are below. Save a separate copy to keep both versions.
            </p>
            <button id="blog-copy" type="button" class="action">Save as new draft</button>
          </div>
          <textarea
            id="blog-title"
            class="field mb-5 text-lg"
            rows="2"
            placeholder="Untitled draft"
            disabled
          ></textarea>
        </div>
        <label for="blog-body-markdown-textarea" class="field-label">Markdown</label>
        <Leaf.leaf_editor
          id="blog-body"
          content={@initial_body}
          mode={:markdown}
          deny={[:visual_mode, :hybrid_mode, :html_mode]}
          preset={:simple}
          height="55vh"
          placeholder="Start writing…"
          export={true}
        />
      </section>
      <article :if={@preview} class="min-w-0 break-words">
        <div class="field-label">Saved preview</div>
        <h1 class="mb-5">{@draft.title}</h1>
        <div class="note-text space-y-4 leading-7">
          {Phoenix.HTML.raw(
            MDEx.to_html!(@draft.body, sanitize: [], extension: [strikethrough: true, table: true])
          )}
        </div>
      </article>
    </div>
    """
  end
end
