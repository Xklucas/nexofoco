defmodule NexoFocoWeb.SalaController do
  @moduledoc """
  Telas das salas de estudo:

    * `index`  - Minhas salas
    * `new`    - Criar sala (`/salas/nova`)
    * `create` - Grava a sala nova (`POST /salas`) e abre a sala pelo código
    * `show`   - A sala (`/salas/:codigo`): lobby e sessão ao vivo

  Entrar numa sala pelo código fica no `NexoFocoWeb.EntradaController`.

  A sala (`show`) vira a LiveView `SalaLive` na C2 (#15).
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Salas
  alias NexoFoco.Salas.Sala

  def index(conn, _params) do
    render(conn, :index, page_title: "Minhas salas")
  end

  # O formulário abre com o ritmo Clássico (25 / 5 min, 4 ciclos). Esses valores estão
  # na struct, não em changes, então não passam pelas validações.
  def new(conn, _params) do
    changeset = Salas.change_sala(%Sala{foco_min: 25, intervalo_min: 5, ciclos: 4})
    render(conn, :new, page_title: "Criar sala", changeset: changeset)
  end

  # O anfitrião é quem está usando o site; o código é sorteado pelo contexto.
  def create(conn, %{"sala" => sala_params}) do
    case Salas.criar_sala(conn.assigns.usuario_atual, sala_params) do
      {:ok, sala} ->
        conn
        |> put_flash(:info, "Sala criada! Compartilhe o código #{sala.codigo} com o grupo.")
        |> redirect(to: ~p"/salas/#{sala.codigo}")

      {:error, %Ecto.Changeset{} = changeset} ->
        render(conn, :new, page_title: "Criar sala", changeset: changeset)
    end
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
end
