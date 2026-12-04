defmodule NexoFocoWeb.SalaController do
  @moduledoc """
  Telas das salas de estudo:

    * `index`  - Minhas salas
    * `new`    - Criar sala
    * `entrar` - Entrar em uma sala pelo código
    * `show`   - A sala: lobby e sessão ao vivo

  A sala ao vivo (`show`) vai virar um LiveView quando a sincronização em
  tempo real for implementada.
  """
  use NexoFocoWeb, :controller

  def index(conn, _params) do
    render(conn, :index, page_title: "Minhas salas")
  end

  def new(conn, _params) do
    render(conn, :new, page_title: "Criar sala")
  end

  def entrar(conn, _params) do
    render(conn, :entrar, page_title: "Entrar em uma sala")
  end

  def show(conn, _params) do
    render(conn, :show, page_title: "Sala de estudo")
  end
end
