defmodule NexoFoco.Sessoes.Meta do
  @moduledoc """
  Uma meta que alguém definiu para uma sessão (tabela `metas`), feita ou não.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias NexoFoco.Contas.Usuario
  alias NexoFoco.Sessoes.Sessao

  schema "metas" do
    field :titulo, :string
    field :concluida, :boolean, default: false

    belongs_to :sessao, Sessao
    belongs_to :usuario, Usuario

    timestamps(type: :utc_datetime)
  end

  @doc """
  Valida o título e se a meta foi feita. `sessao_id` e `usuario_id` são definidos
  por `NexoFoco.Sessoes.registrar_sessao/2`, fora do `cast`.
  """
  def changeset(meta, attrs) do
    meta
    |> cast(attrs, [:titulo, :concluida])
    |> validate_required([:titulo])
    |> validate_length(:titulo, max: 150)
  end
end
