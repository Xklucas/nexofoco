defmodule NexoFoco.Contas.Usuario do
  @moduledoc """
  Uma pessoa que usa o NexoFoco (tabela `usuarios`).

  A senha nunca é guardada: só o `senha_hash`, gerado com `Pbkdf2`.
  O changeset de cadastro (e-mail válido e único, senha com 8+ caracteres e o hash)
  fica com a A1 (#4).
  """
  use Ecto.Schema

  schema "usuarios" do
    field :nome, :string
    field :email, :string
    # redact: true esconde o valor quando o struct aparece em logs e no IEx
    field :senha_hash, :string, redact: true
    field :cor, :string, default: "green"

    timestamps(type: :utc_datetime)
  end
end
