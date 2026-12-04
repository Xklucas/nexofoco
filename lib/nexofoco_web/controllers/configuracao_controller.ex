defmodule NexoFocoWeb.ConfiguracaoController do
  @moduledoc """
  Perfil e preferências do usuário.
  """
  use NexoFocoWeb, :controller

  def edit(conn, _params) do
    render(conn, :edit, page_title: "Configurações")
  end
end
