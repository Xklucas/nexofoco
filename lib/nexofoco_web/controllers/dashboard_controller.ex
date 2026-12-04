defmodule NexoFocoWeb.DashboardController do
  @moduledoc """
  Visão geral: atalhos, estatísticas da semana, salas e sessões recentes.
  """
  use NexoFocoWeb, :controller

  def index(conn, _params) do
    render(conn, :index, page_title: "Visão geral")
  end
end
