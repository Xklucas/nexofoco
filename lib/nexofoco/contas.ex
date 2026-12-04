defmodule NexoFoco.Contas do
  @moduledoc """
  Contas de usuário: buscar quem está usando o sistema.

  Cadastro e login chegam com a A1 (#4); o fim do modo demonstração, com a A2 (#5).
  """
  import Ecto.Query

  alias NexoFoco.Contas.Usuario
  alias NexoFoco.Repo

  @doc """
  Busca um usuário pelo id. Devolve `nil` se o id for `nil` ou não existir.

  Aceita `nil` porque é o que `get_session(conn, :usuario_id)` devolve para quem
  ainda não entrou.
  """
  def buscar_usuario(id) when is_integer(id), do: Repo.get(Usuario, id)
  def buscar_usuario(_id), do: nil

  @doc """
  O usuário do modo demonstração: o primeiro criado (no seed, Lucas).
  Devolve `nil` se o banco ainda não tiver usuários.
  """
  def usuario_demonstracao do
    Repo.one(from u in Usuario, order_by: [asc: u.id], limit: 1)
  end
end
