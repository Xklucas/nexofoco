defmodule NexoFoco.Salas.Sala do
  @moduledoc """
  Uma sala de estudo (tabela `salas`): o ritmo de foco e intervalo, o número de ciclos
  e o código de 6 caracteres que serve de convite.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias NexoFoco.Contas.Usuario

  # Os mesmos temas do formulário "Criar sala" (sala_html/new.html.heex)
  @temas [
    "Estudo em grupo",
    "Matemática",
    "Computação",
    "Leitura",
    "Preparação para provas",
    "Idiomas"
  ]

  schema "salas" do
    field :nome, :string
    field :tema, :string
    field :foco_min, :integer
    field :intervalo_min, :integer
    field :ciclos, :integer
    field :codigo, :string

    belongs_to :anfitriao, Usuario

    timestamps(type: :utc_datetime)
  end

  @doc "Os temas aceitos, na ordem do formulário."
  def temas, do: @temas

  @doc """
  Valida os dados do formulário "Criar sala", com os mesmos limites do `criar.js`.

  `codigo` e `anfitriao_id` ficam fora do `cast`: quem define os dois é o contexto
  `NexoFoco.Salas`, nunca o que vem do navegador.
  """
  def changeset(sala, attrs) do
    sala
    |> cast(attrs, [:nome, :tema, :foco_min, :intervalo_min, :ciclos])
    |> validate_required([:nome, :tema, :foco_min, :intervalo_min, :ciclos])
    |> validate_length(:nome, max: 70)
    |> validate_inclusion(:tema, @temas)
    |> validate_number(:foco_min, greater_than_or_equal_to: 1, less_than_or_equal_to: 120)
    |> validate_number(:intervalo_min, greater_than_or_equal_to: 1, less_than_or_equal_to: 30)
    |> validate_number(:ciclos, greater_than_or_equal_to: 1, less_than_or_equal_to: 8)
    |> unique_constraint(:codigo)
  end
end
