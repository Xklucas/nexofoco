defmodule NexoFocoWeb.UsuarioAtual do
  @moduledoc """
  Identifica o usuário da sessão em `@usuario_atual` e exige login nas páginas
  internas e nas LiveViews protegidas.
  """
  use NexoFocoWeb, :verified_routes
  import Plug.Conn

  alias NexoFoco.Contas
  alias NexoFoco.Contas.Usuario
  alias Phoenix.Controller
  alias Phoenix.LiveView

  # O modo demonstração usava :usuario_id. A chave atual só é gravada após autenticar.
  @chave_sessao :usuario_autenticado_id
  @aviso "Entre na sua conta para acessar esta página."

  def guardar_na_sessao(conn, usuario), do: put_session(conn, @chave_sessao, usuario.id)

  def init(opts), do: opts

  def call(%Plug.Conn{assigns: %{usuario_atual: %Usuario{}}} = conn, :exigir_login),
    do: conn

  def call(conn, :exigir_login) do
    conn
    |> Controller.put_flash(:error, @aviso)
    |> Controller.redirect(to: ~p"/")
    |> halt()
  end

  def call(conn, _opts) do
    assign(conn, :usuario_atual, Contas.buscar_usuario(get_session(conn, @chave_sessao)))
  end

  @doc """
  Protege as rotas do `live_session` que usa `on_mount: NexoFocoWeb.UsuarioAtual`.
  """
  def on_mount(:default, _params, session, socket) do
    socket =
      Phoenix.Component.assign_new(socket, :usuario_atual, fn ->
        Contas.buscar_usuario(session[Atom.to_string(@chave_sessao)])
      end)

    case socket.assigns.usuario_atual do
      %Usuario{} ->
        {:cont, socket}

      nil ->
        socket =
          socket
          |> LiveView.put_flash(:error, @aviso)
          |> LiveView.redirect(to: ~p"/")

        {:halt, socket}
    end
  end
end
