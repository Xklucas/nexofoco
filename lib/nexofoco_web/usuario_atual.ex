defmodule NexoFocoWeb.UsuarioAtual do
  @moduledoc """
  Coloca quem está usando o sistema em `@usuario_atual`: nos controllers, como plug
  (no pipeline `:browser` do router), e nas LiveViews, com `on_mount`.

  ## Modo demonstração (até a A2, #5)

  Ainda não existe login, então:

    * sem nada na sessão, `@usuario_atual` é `NexoFoco.Contas.usuario_demonstracao/0`,
      o primeiro usuário do seed (Lucas);
    * `?como=ID` em qualquer página troca o usuário e guarda a escolha na sessão
      (por exemplo `/dashboard?como=2`). Serve para testar a sala com duas pessoas,
      uma em cada navegador ou janela anônima.

  A A2 tira o modo demonstração: o `usuario_id` passa a vir só do login.
  """
  import Plug.Conn

  alias NexoFoco.Contas

  # ---- Plug (controllers) ----

  def init(opts), do: opts

  def call(conn, _opts) do
    conn = trocar_usuario_demonstracao(conn)
    assign(conn, :usuario_atual, buscar(get_session(conn, :usuario_id)))
  end

  defp trocar_usuario_demonstracao(%Plug.Conn{params: %{"como" => como}} = conn)
       when is_binary(como) do
    case Integer.parse(como) do
      {id, ""} -> put_session(conn, :usuario_id, id)
      _ -> conn
    end
  end

  defp trocar_usuario_demonstracao(conn), do: conn

  # ---- on_mount (LiveViews) ----

  @doc """
  Usado em `live_session ..., on_mount: NexoFocoWeb.UsuarioAtual`.

  Na primeira renderização (HTTP), `assign_new` reaproveita o `@usuario_atual` que o
  plug já colocou na conn; quando o WebSocket conecta, busca de novo pela sessão.
  """
  def on_mount(:default, _params, session, socket) do
    socket =
      Phoenix.Component.assign_new(socket, :usuario_atual, fn ->
        buscar(session["usuario_id"])
      end)

    {:cont, socket}
  end

  defp buscar(usuario_id) do
    Contas.buscar_usuario(usuario_id) || Contas.usuario_demonstracao()
  end
end
