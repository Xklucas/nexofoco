defmodule NexoFocoWeb.SalaController do
  @moduledoc """
  Telas das salas de estudo:

    * `index`  - Minhas salas
    * `new`    - Criar sala
    * `entrar` - Entrar em uma sala pelo código
    * `show`   - A sala (`/salas/:codigo`): lobby e sessão ao vivo
    * `ponte`  - Leva os formulários antigos (`GET /sala`) para a sala

  A sala (`show`) vira a LiveView `SalaLive` na C2 (#15).
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Salas
  alias NexoFoco.Salas.Sala

  def index(conn, _params) do
    render(conn, :index, page_title: "Minhas salas")
  end

  def new(conn, _params) do
    render(conn, :new, page_title: "Criar sala")
  end

  def entrar(conn, _params) do
    render(conn, :entrar, page_title: "Entrar em uma sala")
  end

  def show(conn, %{"codigo" => codigo}) do
    case Salas.buscar_por_codigo(codigo) do
      nil ->
        conn
        |> put_flash(:error, "Sala não encontrada. Confira o código e tente novamente.")
        |> redirect(to: ~p"/entrar")

      sala ->
        render(conn, :show, page_title: sala.nome, sala: sala)
    end
  end

  # Ponte temporária: os formulários de entrar e de criar sala ainda enviam GET /sala.
  # Sai quando a B1 (#9) e a B2 (#10) trocarem esses formulários por POST.

  # "Entrar com código": /sala?codigo=NX4K7Q → /salas/NX4K7Q
  def ponte(conn, %{"codigo" => codigo}) do
    redirect(conn, to: ~p"/salas/#{codigo}")
  end

  # "Criar sala": a sala ainda não é salva no banco (isso é a B1), então é montada só
  # para mostrar, sem código. O sala.js sorteia um, como fazia antes.
  def ponte(conn, %{"nome" => nome} = params) do
    sala = %Sala{
      nome: nome,
      tema: params["tema"],
      foco_min: params["foco"],
      intervalo_min: params["intervalo"],
      ciclos: params["ciclos"]
    }

    render(conn, :show, page_title: nome, sala: sala)
  end

  def ponte(conn, _params) do
    redirect(conn, to: ~p"/entrar")
  end
end
