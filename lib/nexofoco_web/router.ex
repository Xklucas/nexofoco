defmodule NexoFocoWeb.Router do
  use NexoFocoWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {NexoFocoWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", NexoFocoWeb do
    pipe_through :browser

    get "/", AcessoController, :new
    get "/dashboard", DashboardController, :index

    get "/salas", SalaController, :index
    get "/criar", SalaController, :new
    get "/entrar", SalaController, :entrar
    get "/sala", SalaController, :show

    get "/historico", SessaoController, :index
    get "/resumo", SessaoController, :show

    get "/estatisticas", EstatisticaController, :index
    get "/configuracoes", ConfiguracaoController, :edit
  end

  # Other scopes may use custom stacks.
  # scope "/api", NexoFocoWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:nexofoco, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: NexoFocoWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
