defmodule NexoFocoWeb.SessaoController do
  @moduledoc """
  Sessões de estudo já encerradas:

    * `index` - Histórico
    * `show`  - Resumo de uma sessão

  "Sessão" aqui é a sessão de estudo do grupo, não a sessão de login
  (que fica com o `NexoFocoWeb.AcessoController`).
  """
  use NexoFocoWeb, :controller

  def index(conn, _params) do
    render(conn, :index, page_title: "Histórico")
  end

  def show(conn, _params) do
    render(conn, :show, page_title: "Resumo da sessão")
  end
end
