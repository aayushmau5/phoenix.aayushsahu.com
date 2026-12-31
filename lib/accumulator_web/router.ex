defmodule AccumulatorWeb.Router do
  use AccumulatorWeb, :router

  import AccumulatorWeb.UserAuth
  import Phoenix.LiveDashboard.Router

  pipeline :browser do
    plug :accepts, [
      "html"
    ]

    plug :fetch_session
    plug :fetch_live_flash

    plug :put_root_layout,
      html: {AccumulatorWeb.Layouts, :root}

    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :api_auth do
    plug :accepts, ["json"]
    plug AccumulatorWeb.ApiAuth
  end

  scope "/", AccumulatorWeb do
    pipe_through [:browser]

    get "/", PageController, :home
    get "/redirect", PageController, :redirect
    live "/dashboard", DashboardLive
    live "/daily-dashboard", DailyDashboardLive
    live "/devices", DevicesLive
    delete "/logout", UserSessionController, :delete

    live "/notes/public/:id", NotesPublicLive
  end

  scope "/api", AccumulatorWeb do
    pipe_through :api

    get "/photos", PhotoController, :index
  end

  scope "/api/cli", AccumulatorWeb.CLI do
    pipe_through :api

    post "/login", SessionController, :create
  end

  scope "/api/cli", AccumulatorWeb.CLI do
    pipe_through :api_auth

    delete "/logout", SessionController, :delete
    get "/me", SessionController, :show

    get "/bin", BinController, :index
    post "/bin", BinController, :create
    get "/bin/:id", BinController, :show
    patch "/bin/:id", BinController, :update
    delete "/bin/:id", BinController, :delete

    get "/photos", PhotoController, :index
    post "/photos", PhotoController, :create
    patch "/photos/:id", PhotoController, :update
    delete "/photos/:id", PhotoController, :delete
  end

  if Application.compile_env(:accumulator, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).

    scope "/dev" do
      pipe_through :browser

      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", AccumulatorWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated]

    live_session :redirect_if_user_is_authenticated,
      on_mount: [{AccumulatorWeb.UserAuth, :redirect_if_user_is_authenticated}] do
      live "/login", UserLoginLive, :new
    end

    post "/login", UserSessionController, :create
  end

  scope "/", AccumulatorWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_dashboard "/livedashboard", metrics: AccumulatorWeb.Telemetry

    live_session :bin,
      on_mount: [{AccumulatorWeb.UserAuth, :ensure_authenticated}] do
      # LiveBin
      live "/bin", BinLive.Home
      live "/bin/create", BinLive.Create
      live "/bin/:id/show", BinLive.Show
      live "/bin/:id/edit", BinLive.Edit
    end

    live_session :sessions,
      on_mount: [{AccumulatorWeb.UserAuth, :ensure_authenticated}] do
      live "/sessions", SessionsLive
    end

    live_session :blogs,
      on_mount: [{AccumulatorWeb.UserAuth, :ensure_authenticated}] do
      live "/blogs", BlogsLive
      live "/blogs/:id", BlogsLive
    end

    live_session :notes,
      on_mount: [{AccumulatorWeb.UserAuth, :ensure_authenticated}] do
      # Notes
      live "/notes", NotesLive
      live "/notes/:id", NotesLive
    end

    live_session :plants,
      on_mount: [{AccumulatorWeb.UserAuth, :ensure_authenticated}] do
      # Plants
      live "/plants", PlantLive.Index, :index
      live "/plants/new", PlantLive.Index, :new
      live "/plants/new/ai", PlantLive.Index, :new_ai
      live "/plants/:id", PlantLive.Show, :show
      live "/plants/:id/edit", PlantLive.Show, :edit
    end

    live_session :comments,
      on_mount: [{AccumulatorWeb.UserAuth, :ensure_authenticated}] do
      # Comments Dashboard
      live "/comments", CommentsLive
    end

    live_session :contact_messages,
      on_mount: [{AccumulatorWeb.UserAuth, :ensure_authenticated}] do
      # Contact Messages Dashboard
      live "/contact-messages", ContactMessagesLive
    end

    live_session :photos,
      on_mount: [{AccumulatorWeb.UserAuth, :ensure_authenticated}] do
      live "/photos", PhotosLive
    end
  end
end
