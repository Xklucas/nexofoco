defmodule NexoFocoWeb.Router do
  use NexoFocoWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {NexoFocoWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug NexoFocoWeb.UsuarioAtual
  end

  pipeline :exigir_login do
    plug NexoFocoWeb.UsuarioAtual, :exigir_login
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  # As rotas estão em blocos, um por frente do plano (issues #3 a #19), para que
  # cada pessoa mexa só no seu bloco e os merges não se atropelem.

  # Páginas públicas
  scope "/", NexoFocoWeb do
    pipe_through :browser

    # Frente A · Contas e acesso
    get "/", AcessoController, :new
    post "/cadastro", AcessoController, :cadastrar
    post "/acesso", AcessoController, :entrar
    delete "/acesso", AcessoController, :sair
  end

  # Páginas internas
  scope "/", NexoFocoWeb do
    pipe_through [:browser, :exigir_login]

    # Frente A · Contas e acesso
    get "/configuracoes", ConfiguracaoController, :edit
    put "/configuracoes", ConfiguracaoController, :update

    # Frente B · Salas, histórico e estatísticas
    # /salas/nova fica acima de /salas/:codigo, da Frente C: o router testa as rotas
    # em ordem, e "nova" também casaria com :codigo.
    get "/dashboard", DashboardController, :index
    get "/salas", SalaController, :index
    get "/salas/nova", SalaController, :new
    post "/salas", SalaController, :create
    get "/entrar", SalaController, :entrar
    get "/historico", SessaoController, :index
    get "/historico/:id", SessaoController, :show
    get "/estatisticas", EstatisticaController, :index
    # Ponte para o formulário de entrar, que ainda envia GET /sala; sai com a B2 (#10)
    get "/sala", SalaController, :ponte

    # Ponte para o formulário de encerrar da sala, que ainda envia GET /resumo; sai com a C5 (#18)
    get "/resumo", SessaoController, :ponte

    # Frente C · Sala ao vivo
    # O pipeline :exigir_login protege a primeira carga (HTTP), e o on_mount protege
    # a conexão da LiveView, que não passa pelo pipeline.
    live_session :sala, on_mount: NexoFocoWeb.UsuarioAtual do
      live "/salas/:codigo", SalaLive
    end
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
