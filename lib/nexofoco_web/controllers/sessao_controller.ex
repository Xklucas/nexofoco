defmodule NexoFocoWeb.SessaoController do
  @moduledoc """
  Sessões de estudo já encerradas:

    * `index` - Histórico (`/historico`)
    * `show`  - Resumo de uma sessão (`/historico/:id`). No fim de uma sessão, a sala
      leva todos os participantes para cá.

  "Sessão" aqui é a sessão de estudo do grupo, não a sessão de login
  (que fica com o `NexoFocoWeb.AcessoController`).
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Sessoes

  def index(conn, _params) do
    sessoes = Sessoes.listar_sessoes(conn.assigns.usuario_atual)
    render(conn, :index, page_title: "Histórico", sessoes: sessoes)
  end

  # Pattern matching no 2º argumento: extrai o "id" que veio da URL (/historico/:id).
  # Só quem participou vê o resumo: se o id não existir, ou se a pessoa não estava na
  # sessão, buscar_sessao!/2 levanta Ecto.NoResultsError e o Phoenix responde 404.
  def show(conn, %{"id" => id}) do
    sessao = Sessoes.buscar_sessao!(conn.assigns.usuario_atual, id)
    render(conn, :show, page_title: "Resumo da sessão", sessao: sessao)
  end
end
