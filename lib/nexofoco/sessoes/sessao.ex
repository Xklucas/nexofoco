defmodule NexoFoco.Sessoes.Sessao do
  @moduledoc """
  Uma sessão de estudo que já terminou (tabela `sessoes`). É o que aparece no
  histórico e no resumo.

  `motivo` diz como ela acabou: `"concluida"` (o grupo fez todos os ciclos) ou
  `"encerrada"` (o anfitrião parou antes).
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias NexoFoco.Contas.Usuario
  alias NexoFoco.Salas.Sala
  alias NexoFoco.Sessoes.{Meta, Participacao}

  @motivos ~w(concluida encerrada)

  schema "sessoes" do
    field :iniciada_em, :utc_datetime
    field :encerrada_em, :utc_datetime
    field :motivo, :string
    field :ciclos_concluidos, :integer, default: 0
    field :ciclos_planejados, :integer
    field :fases_puladas, :integer, default: 0
    field :foco_segundos, :integer, default: 0

    belongs_to :sala, Sala
    has_many :metas, Meta
    many_to_many :participantes, Usuario, join_through: Participacao

    timestamps(type: :utc_datetime)
  end

  @doc """
  Valida o resultado de uma sessão. `sala_id` e `ciclos_planejados` não passam pelo
  `cast`: `NexoFoco.Sessoes.registrar_sessao/2` copia os dois da sala.
  """
  def changeset(sessao, attrs) do
    sessao
    |> cast(attrs, [
      :iniciada_em,
      :encerrada_em,
      :motivo,
      :ciclos_concluidos,
      :fases_puladas,
      :foco_segundos
    ])
    |> validate_required([:iniciada_em, :encerrada_em, :motivo])
    |> validate_inclusion(:motivo, @motivos)
    |> validate_number(:ciclos_concluidos, greater_than_or_equal_to: 0)
    |> validate_number(:fases_puladas, greater_than_or_equal_to: 0)
    |> validate_number(:foco_segundos, greater_than_or_equal_to: 0)
    |> validar_horarios()
  end

  defp validar_horarios(changeset) do
    inicio = get_field(changeset, :iniciada_em)
    fim = get_field(changeset, :encerrada_em)

    if inicio && fim && DateTime.compare(fim, inicio) == :lt do
      add_error(changeset, :encerrada_em, "não pode ser antes do início")
    else
      changeset
    end
  end
end
