defmodule NexoFocoWeb.DashboardController do
  @moduledoc """
  Visão geral: atalhos, estatísticas da semana, salas e sessões recentes.
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Salas
  alias NexoFoco.Sessoes

  def index(conn, _params) do
    usuario = conn.assigns.usuario_atual

    # listar_salas/1 e listar_sessoes/1 já vêm da mais recente para a mais antiga
    salas = usuario |> Salas.listar_salas() |> Enum.take(3)
    sessoes_recentes = usuario |> Sessoes.listar_sessoes() |> Enum.take(3)

    render(conn, :index,
      page_title: "Visão geral",
      salas: salas,
      sessoes_recentes: sessoes_recentes
    )
  end
end
