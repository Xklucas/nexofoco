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

    # Os cartões e o gráfico "Foco na semana" são os mesmos das Estatísticas
    render(conn, :index,
      page_title: "Visão geral",
      salas: salas,
      sessoes_recentes: sessoes_recentes,
      totais: Sessoes.totais(usuario),
      metas: Sessoes.contar_metas(usuario),
      foco_por_dia: Sessoes.foco_por_dia(usuario)
    )
  end
end
