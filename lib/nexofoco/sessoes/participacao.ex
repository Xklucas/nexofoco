defmodule NexoFoco.Sessoes.Participacao do
  @moduledoc """
  Liga uma sessão a cada pessoa que estudou nela (tabela `participacoes`).
  É a tabela do meio do `many_to_many :participantes` de `NexoFoco.Sessoes.Sessao`.
  """
  use Ecto.Schema

  alias NexoFoco.Contas.Usuario
  alias NexoFoco.Sessoes.Sessao

  schema "participacoes" do
    belongs_to :sessao, Sessao
    belongs_to :usuario, Usuario

    timestamps(type: :utc_datetime)
  end
end
