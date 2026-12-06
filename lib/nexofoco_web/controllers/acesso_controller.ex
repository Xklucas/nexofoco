defmodule NexoFocoWeb.AcessoController do
  @moduledoc """
  Tela de acesso: entrar ou criar conta.
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Contas
  alias Phoenix.Component
  alias Plug.CSRFProtection

  def new(conn, %{"modo" => "criar"}), do: renderizar_formulario(conn, :criar)
  def new(conn, _params), do: renderizar_formulario(conn, :entrar)

  def cadastrar(conn, params) do
    case Contas.cadastrar_usuario(params) do
      {:ok, usuario} ->
        iniciar_sessao(conn, usuario)

      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> renderizar_formulario(:criar, params, changeset.errors)
    end
  end

  def entrar(conn, params) do
    case Contas.autenticar_usuario(params["email"], params["senha"]) do
      nil ->
        conn
        |> put_status(:unprocessable_entity)
        |> renderizar_formulario(:entrar, params, senha: {"E-mail ou senha inválidos.", []})

      usuario ->
        iniciar_sessao(conn, usuario)
    end
  end

  defp iniciar_sessao(conn, usuario) do
    CSRFProtection.delete_csrf_token()

    conn
    |> configure_session(renew: true)
    |> clear_session()
    |> put_session(:usuario_id, usuario.id)
    |> redirect(to: ~p"/dashboard")
  end

  defp renderizar_formulario(conn, modo, params \\ %{}, erros \\ []) do
    valores =
      Map.filter(Map.take(params, ["nome", "email"]), fn {_campo, valor} ->
        is_binary(valor)
      end)

    render(conn, :new, modo: modo, form: Component.to_form(valores, errors: erros))
  end
end
