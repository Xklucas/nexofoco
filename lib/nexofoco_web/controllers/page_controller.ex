defmodule NexoFocoWeb.PageController do
  use NexoFocoWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
