defmodule NexoFocoWeb.EstatisticaController do
  @moduledoc """
  Estatísticas de foco do usuário.
  """
  use NexoFocoWeb, :controller

  def index(conn, _params) do
    render(conn, :index, page_title: "Estatísticas")
  end
end
