defmodule NexoFocoWeb.EstatisticaController do
  @moduledoc """
  Estatísticas de foco do usuário, calculadas das sessões de que ele participou.
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Sessoes

  def index(conn, _params) do
    usuario = conn.assigns.usuario_atual

    render(conn, :index,
      page_title: "Estatísticas",
      totais: Sessoes.totais(usuario),
      metas: Sessoes.contar_metas(usuario),
      foco_por_dia: Sessoes.foco_por_dia(usuario),
      foco_por_tema: Sessoes.foco_por_tema(usuario),
      foco_por_sala: Sessoes.foco_por_sala(usuario)
    )
  end
end
