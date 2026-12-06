defmodule NexoFoco.Salas.Sala do
  @moduledoc """
  Uma sala de estudo (tabela `salas`): o ritmo de foco e intervalo, o número de ciclos
  e o código de 6 caracteres que serve de convite.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias NexoFoco.Contas.Usuario
  alias NexoFoco.Sessoes.Sessao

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
    has_many :sessoes, Sessao

    timestamps(type: :utc_datetime)
  end

  @doc "Os temas aceitos, na ordem do formulário."
  def temas, do: @temas

  @doc """
  Valida os dados do formulário "Criar sala" com os limites que o `criar.js` usava,
  e com mensagens em português, que voltam no formulário ao lado de cada campo.

  `codigo` e `anfitriao_id` ficam fora do `cast`: quem define os dois é o contexto
  `NexoFoco.Salas`, nunca o que vem do navegador.
  """
  def changeset(sala, attrs) do
    sala
    |> cast(attrs, [:nome, :tema, :foco_min, :intervalo_min, :ciclos])
    |> validate_required(:nome, message: "Dê um nome para a sala.")
    |> validate_required(:tema, message: "Escolha um tema.")
    |> validate_required(:foco_min, message: "Informe o tempo de foco.")
    |> validate_required(:intervalo_min, message: "Informe o tempo de intervalo.")
    |> validate_required(:ciclos, message: "Informe o número de ciclos.")
    |> validate_length(:nome, max: 70, message: "Use no máximo 70 caracteres.")
    |> validate_inclusion(:tema, @temas, message: "Escolha um dos temas da lista.")
    |> validate_number(:foco_min,
      greater_than_or_equal_to: 1,
      less_than_or_equal_to: 120,
      message: "O foco deve ter de 1 a 120 minutos."
    )
    |> validate_number(:intervalo_min,
      greater_than_or_equal_to: 1,
      less_than_or_equal_to: 30,
      message: "O intervalo deve ter de 1 a 30 minutos."
    )
    |> validate_number(:ciclos,
      greater_than_or_equal_to: 1,
      less_than_or_equal_to: 8,
      message: "A sala tem de 1 a 8 ciclos."
    )
    |> unique_constraint(:codigo)
  end
end
