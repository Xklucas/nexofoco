defmodule NexoFoco.Contas do
  @moduledoc """
  Cadastro, autenticação e consulta de usuários.
  """
  alias NexoFoco.Contas.Usuario
  alias NexoFoco.Repo

  def cadastrar_usuario(attrs) do
    %Usuario{}
    |> Usuario.cadastro_changeset(attrs)
    |> Repo.insert()
  end

  def autenticar_usuario(email, senha) when is_binary(email) and is_binary(senha) do
    case Repo.get_by(Usuario, email: Usuario.normalizar_email(email)) do
      %Usuario{} = usuario ->
        if Pbkdf2.verify_pass(senha, usuario.senha_hash), do: usuario

      nil ->
        Pbkdf2.no_user_verify()
        nil
    end
  end

  def autenticar_usuario(_email, _senha), do: nil

  def alterar_perfil(%Usuario{} = usuario), do: Usuario.perfil_changeset(usuario, %{})

  def atualizar_perfil(%Usuario{} = usuario, attrs) do
    usuario
    |> Usuario.perfil_changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Busca um usuário pelo id. Devolve `nil` se o id for `nil` ou não existir.
  """
  def buscar_usuario(id) when is_integer(id), do: Repo.get(Usuario, id)
  def buscar_usuario(_id), do: nil
end
