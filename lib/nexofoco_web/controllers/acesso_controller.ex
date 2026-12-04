defmodule NexoFocoWeb.AcessoController do
  @moduledoc """
  Tela de acesso: entrar ou criar conta.

  Por enquanto só mostra a tela. Na etapa de autenticação ganha as ações
  que recebem o formulário (entrar, cadastrar e sair).
  """
  use NexoFocoWeb, :controller

  def new(conn, _params) do
    render(conn, :new)
  end
end
