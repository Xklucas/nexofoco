defmodule NexoFocoWeb.SalaController do
  @moduledoc """
  Telas das salas de estudo:

    * `index`  - Minhas salas
    * `new`    - Criar sala (`/salas/nova`)
    * `create` - Grava a sala nova (`POST /salas`) e abre a sala pelo código

  Entrar numa sala pelo código fica no `NexoFocoWeb.EntradaController`, e a sala
  em si (`/salas/:codigo`) é a LiveView `NexoFocoWeb.SalaLive`.
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Salas
  alias NexoFoco.Salas.Sala

  # Só as salas de quem está usando o site: as que criou e as em que já estudou
  def index(conn, _params) do
    salas = Salas.listar_salas(conn.assigns.usuario_atual)
    render(conn, :index, page_title: "Minhas salas", salas: salas)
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
end
