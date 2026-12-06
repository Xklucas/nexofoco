defmodule NexoFoco.Contas.Usuario do
  @moduledoc """
  Uma pessoa que usa o NexoFoco (tabela `usuarios`).

  A senha nunca é guardada: só o `senha_hash`, gerado com `Pbkdf2`.
  """
  use Ecto.Schema
  import Ecto.Changeset

  @cores_perfil [
    {"green", "Verde"},
    {"peach", "Pêssego"},
    {"purple", "Lilás"},
    {"yellow", "Amarelo"},
    {"blue", "Azul"}
  ]
  @valores_das_cores Enum.map(@cores_perfil, &elem(&1, 0))

  schema "usuarios" do
    field :nome, :string
    field :email, :string
    field :senha, :string, virtual: true, redact: true
    # redact: true esconde o valor quando o struct aparece em logs e no IEx
    field :senha_hash, :string, redact: true
    field :cor, :string, default: "green"

    timestamps(type: :utc_datetime)
  end

  def cadastro_changeset(usuario, attrs) do
    usuario
    |> cast(attrs, [:nome, :email, :senha])
    |> update_change(:nome, &normalizar_nome/1)
    |> update_change(:email, &normalizar_email/1)
    |> validate_required([:nome], message: "Informe o seu nome.")
    |> validate_required([:email], message: "Informe o seu e-mail.")
    |> validate_required([:senha], message: "Informe a sua senha.")
    |> validate_length(:nome, max: 255, message: "O nome deve ter até 255 caracteres.")
    |> validate_length(:email, max: 255, message: "O e-mail deve ter até 255 caracteres.")
    |> validate_format(:email, ~r/\A[^\s@]+@[^\s@]+\.[^\s@]+\z/u,
      message: "Informe um e-mail válido."
    )
    |> validate_length(:senha, min: 8, message: "A senha deve ter pelo menos 8 caracteres.")
    |> unique_constraint(:email, message: "Este e-mail já está cadastrado.")
    |> gerar_hash()
  end

  def normalizar_email(email), do: email |> String.trim() |> String.downcase()

  def cores_perfil, do: @cores_perfil

  def perfil_changeset(usuario, attrs) do
    usuario
    |> cast(attrs, [:nome, :cor])
    |> update_change(:nome, &normalizar_nome/1)
    |> validate_required([:nome], message: "Informe o seu nome.")
    |> validate_required([:cor], message: "Escolha uma cor para o avatar.")
    |> validate_length(:nome,
      min: 2,
      max: 60,
      message: "Use um nome de 2 a 60 caracteres."
    )
    |> validate_inclusion(:cor, @valores_das_cores, message: "Escolha uma cor válida.")
  end

  defp normalizar_nome(nil), do: nil
  defp normalizar_nome(nome), do: String.trim(nome)

  defp gerar_hash(%Ecto.Changeset{valid?: true} = changeset) do
    senha = get_change(changeset, :senha)

    changeset
    |> put_change(:senha_hash, Pbkdf2.hash_pwd_salt(senha))
    |> delete_change(:senha)
  end

  defp gerar_hash(changeset), do: changeset
end
