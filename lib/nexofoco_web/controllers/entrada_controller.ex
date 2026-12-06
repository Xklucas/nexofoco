defmodule NexoFocoWeb.EntradaController do
  @moduledoc """
  Entrar em uma sala pelo código:

    * `new`    - O formulário do código (`/entrar`)
    * `create` - Procura a sala do código digitado (`POST /entrar`) e abre a sala

  Como o login, entrar não grava nada no banco: o formulário não tem changeset e é
  montado no template com `to_form(%{}, as: :entrada)`. O dashboard tem uma cópia
  dele, que também envia `POST /entrar`.
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Salas
  alias NexoFoco.Salas.Sala

  def new(conn, _params) do
    render(conn, :new, page_title: "Entrar em uma sala")
  end

  # buscar_por_codigo/1 aceita minúsculas e espaços
  def create(conn, %{"entrada" => %{"codigo" => codigo}}) do
    case Salas.buscar_por_codigo(codigo) do
      %Sala{} = sala ->
        conn
        |> put_flash(:info, "Você entrou na sala #{sala.nome}.")
        |> redirect(to: ~p"/salas/#{sala.codigo}")

      nil ->
        conn
        |> put_flash(:error, "Sala não encontrada. Confira o código e tente novamente.")
        |> render(:new, page_title: "Entrar em uma sala")
    end
  end
end
