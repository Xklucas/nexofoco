defmodule NexoFocoWeb.ConfiguracaoController do
  @moduledoc """
  Perfil e preferências do usuário.
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Contas
  alias NexoFoco.Contas.Usuario
  alias Phoenix.Component

  def edit(conn, _params) do
    renderizar_perfil(conn, Contas.alterar_perfil(conn.assigns.usuario_atual))
  end

  def update(conn, %{"perfil" => attrs}) when is_map(attrs) do
    case Contas.atualizar_perfil(conn.assigns.usuario_atual, attrs) do
      {:ok, _usuario} ->
        conn
        |> put_flash(:info, "Perfil atualizado!")
        |> put_status(:see_other)
        |> redirect(to: ~p"/configuracoes")

      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> renderizar_perfil(changeset)
    end
  end

  defp renderizar_perfil(conn, changeset) do
    render(conn, :edit,
      page_title: "Configurações",
      form: Component.to_form(changeset, as: :perfil),
      cores: Usuario.cores_perfil()
    )
  end
end
