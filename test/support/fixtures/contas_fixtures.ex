defmodule NexoFoco.ContasFixtures do
  @moduledoc """
  Cria usuários para os testes.
  """
  alias NexoFoco.Contas.Usuario
  alias NexoFoco.Repo

  def email_unico, do: "usuario#{System.unique_integer([:positive])}@nexofoco.test"

  @doc """
  Insere um usuário com senha `12345678`. Os campos de `attrs` substituem os padrões.

  Insere o struct direto porque o cadastro com changeset é da A1 (#4); quando ele
  existir, esta fixture pode passar a usá-lo.
  """
  def usuario_fixture(attrs \\ %{}) do
    padrao = %{
      nome: "Pessoa de Teste",
      email: email_unico(),
      cor: "green",
      senha_hash: Pbkdf2.hash_pwd_salt("12345678")
    }

    Repo.insert!(struct!(Usuario, Map.merge(padrao, Map.new(attrs))))
  end
end
