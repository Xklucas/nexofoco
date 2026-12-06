defmodule NexoFocoWeb.SessaoController do
  @moduledoc """
  Sessões de estudo já encerradas:

    * `index` - Histórico (`/historico`)
    * `show`  - Resumo de uma sessão (`/historico/:id`)
    * `ponte` - Leva o formulário de encerrar da sala (`GET /resumo`) para o histórico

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
  # Se o id não existir, buscar_sessao!/1 levanta Ecto.NoResultsError e o Phoenix responde 404.
  def show(conn, %{"id" => id}) do
    sessao = Sessoes.buscar_sessao!(id)
    render(conn, :show, page_title: "Resumo da sessão", sessao: sessao)
  end

  # Ponte temporária: o formulário de encerrar da sala ainda envia GET /resumo, com os
  # resultados na URL, mas o resumo agora vem do banco. Sai com a C5 (#18), que grava
  # a sessão e leva todos para /historico/:id.
  def ponte(conn, _params) do
    redirect(conn, to: ~p"/historico")
  end
end
