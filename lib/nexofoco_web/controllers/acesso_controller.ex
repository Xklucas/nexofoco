defmodule NexoFocoWeb.AcessoController do
  @moduledoc """
  Tela de acesso: entrar ou criar conta.
  """
  use NexoFocoWeb, :controller

  alias NexoFoco.Contas
  alias NexoFoco.Contas.Usuario
  alias NexoFocoWeb.UsuarioAtual
  alias Phoenix.Component
  alias Plug.CSRFProtection

  # Quem já está logado não precisa da tela de acesso: abrir o site numa aba nova
  # (http://localhost:4000) leva direto ao dashboard, em vez de pedir o login de novo.
  def new(%Plug.Conn{assigns: %{usuario_atual: %Usuario{}}} = conn, _params) do
    redirect(conn, to: ~p"/dashboard")
  end

  def new(conn, %{"modo" => "criar"}), do: renderizar_formulario(conn, :criar)
  def new(conn, _params), do: renderizar_formulario(conn, :entrar)

  def cadastrar(conn, params) do
    case Contas.cadastrar_usuario(params) do
      {:ok, usuario} ->
        iniciar_sessao(conn, usuario, "Conta criada com sucesso.")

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
        iniciar_sessao(conn, usuario, "Login realizado com sucesso.")
    end
  end

  def sair(conn, _params) do
    CSRFProtection.delete_csrf_token()

    conn
    |> clear_session()
    |> configure_session(drop: true)
    |> put_status(:see_other)
    |> redirect(to: ~p"/")
  end

  defp iniciar_sessao(conn, usuario, mensagem) do
    CSRFProtection.delete_csrf_token()

    conn
    |> configure_session(renew: true)
    |> clear_session()
    |> UsuarioAtual.guardar_na_sessao(usuario)
    |> put_flash(:info, mensagem)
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
