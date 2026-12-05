defmodule NexoFocoWeb.DashboardController do
  @moduledoc """
  Visão geral: atalhos, estatísticas da semana, salas e sessões recentes.
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Sessoes

  def index(conn, _params) do
    # listar_sessoes/1 já vem da mais recente para a mais antiga
    sessoes_recentes =
      conn.assigns.usuario_atual
      |> Sessoes.listar_sessoes()
      |> Enum.take(3)

    render(conn, :index, page_title: "Visão geral", sessoes_recentes: sessoes_recentes)
  end
end
