defmodule AccumulatorWeb.Components.Notes.NotesNavbar do
  use AccumulatorWeb, :html

  import Phoenix.Component

  attr :current_user, :map, required: true
  attr :workspaces, :list, default: []
  attr :selected_workspace, :map, default: nil

  def notes_navbar(assigns) do
    ~H"""
    <nav class="site-nav" aria-label="Main">
      <a class="wordmark" href={~p"/"}>Accumulator</a>
      <div class="nav-shortcuts">
        <a href={~p"/dashboard"}>Dashboard</a>
        <a href={if @current_user, do: ~p"/notes", else: ~p"/notes/public/default"}>Notes</a>
        <a :if={@current_user} href={~p"/bin"}>Bin</a>
        <a :if={@current_user} href={~p"/plants"}>Plants</a>
        <a :if={@current_user} href={~p"/photos"}>Photos</a>
      </div>
      <a :if={!@current_user} href={~p"/login"} class="nav-login">Log in</a>
      <button id="navbar-toggle" type="button" popovertarget="navbar">
        Menu <span aria-hidden="true">+</span>
      </button>
      <div id="navbar" popover="auto">
        <ul class="mb-6 space-y-1">
          <.navbar_link to={~p"/"}>
            <Heroicons.home class="w-5 h-5" /> home
          </.navbar_link>
          <.navbar_link to={~p"/dashboard"}>
            <Heroicons.arrow_trending_up class="w-5 h-5" /> dashboard
          </.navbar_link>
          <.navbar_link to={~p"/redirect"}>
            <Heroicons.link class="w-5 h-5" /> redirect
          </.navbar_link>
          <.navbar_link :if={@current_user} to={~p"/bin"}>
            <Heroicons.trash class="w-5 h-5" /> bin
          </.navbar_link>
          <.navbar_link :if={@current_user} to={~p"/notes"}>
            <Heroicons.pencil_square class="w-5 h-5" /> notes
          </.navbar_link>
          <.navbar_link :if={!@current_user} to={~p"/notes/public/default"}>
            <Heroicons.pencil_square class="w-5 h-5" /> notes
          </.navbar_link>
          <.navbar_link :if={@current_user} to={~p"/blogs"}>
            <Heroicons.document_text class="w-5 h-5" /> blogs
          </.navbar_link>
          <.navbar_link :if={@current_user} to={~p"/plants"}>
            <Heroicons.globe_asia_australia class="w-5 h-5" /> plants
          </.navbar_link>
          <.navbar_link :if={@current_user} to={~p"/photos"}>
            <Heroicons.photo class="w-5 h-5" /> photos
          </.navbar_link>
          <.navbar_link :if={@current_user} to={~p"/comments"}>
            <Heroicons.chat_bubble_left_ellipsis class="w-5 h-5" /> comments
          </.navbar_link>
          <.navbar_link :if={@current_user} to={~p"/contact-messages"}>
            <Heroicons.user_plus class="w-5 h-5" /> contact messages
          </.navbar_link>
          <.navbar_link :if={@current_user} to={~p"/sessions"}>
            <Heroicons.globe_alt class="w-5 h-5" /> sessions
          </.navbar_link>
          <.navbar_link :if={@current_user} to={~p"/livedashboard"}>
            <Heroicons.rectangle_group class="w-5 h-5" /> livedashboard
          </.navbar_link>
        </ul>

        <%= if @workspaces && length(@workspaces) > 0 do %>
          <div class="border-t border-gray-700 pt-4 mb-4">
            <h3 class="text-gray-400 font-semibold mb-2">Workspaces</h3>
            <ul>
              <li :for={workspace <- @workspaces} class="my-1" id={"menu-workspace-#{workspace.id}"}>
                <.link
                  href={
                    if @current_user,
                      do: ~p"/notes/#{workspace.id}",
                      else: ~p"/notes/public/#{workspace.id}"
                  }
                  class="block p-2 text-sm muted"
                  aria-current={
                    @selected_workspace && workspace.id == @selected_workspace.id && "page"
                  }
                >
                  {workspace.title}
                  <%= if workspace.is_public do %>
                    <span class="inline-block ml-1">
                      <Heroicons.globe_europe_africa class="h-3 w-3 inline" />
                    </span>
                  <% end %>
                </.link>
              </li>
            </ul>
          </div>
        <% end %>
        <div :if={@current_user} class="account">
          <div class="truncate">{@current_user.email}</div>
          <.link href={~p"/logout"} method="delete">Log out</.link>
        </div>
        <a :if={!@current_user} class="account" href={~p"/login"}>Log in</a>
      </div>
    </nav>
    """
  end
end
