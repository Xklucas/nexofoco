defmodule NexoFocoWeb.UsuarioAtualTest do
  use NexoFocoWeb.ConnCase, async: true

  import NexoFoco.ContasFixtures

  alias NexoFocoWeb.UsuarioAtual

  setup do
    %{usuario: usuario_fixture()}
  end

  describe "páginas internas" do
    test "redireciona todas as rotas sem sessão e mostra o aviso na tela de acesso", %{conn: conn} do
      for path <- [
            ~p"/dashboard",
            ~p"/configuracoes",
            ~p"/salas",
            ~p"/salas/nova",
            ~p"/entrar",
            ~p"/historico",
            ~p"/historico/1",
            ~p"/estatisticas",
            ~p"/sala",
            ~p"/resumo",
            ~p"/salas/NX4K7Q"
          ] do
        assert conn |> get(path) |> redirected_to() == ~p"/"
      end

      html = conn |> get(~p"/dashboard") |> get(~p"/") |> html_response(200)
      assert html =~ ~s(id="aviso-acesso")
      assert html =~ "Entre na sua conta para acessar esta página."
    end

    test "carrega o usuário pelo id da sessão e ignora parâmetros de troca", ctx do
      outro = usuario_fixture()

      conn =
        ctx.conn
        |> init_test_session(usuario_autenticado_id: ctx.usuario.id)
        |> get(~p"/dashboard?como=#{outro.id}")

      assert html_response(conn, 200)
      assert conn.assigns.usuario_atual == ctx.usuario
    end

    test "redireciona uma sessão cujo usuário não existe mais", %{conn: conn} do
      conn = conn |> init_test_session(usuario_autenticado_id: -1) |> get(~p"/dashboard")

      assert redirected_to(conn) == ~p"/"
    end

    test "ignora a sessão antiga da demonstração", %{conn: conn, usuario: usuario} do
      conn = conn |> init_test_session(usuario_id: usuario.id) |> get(~p"/dashboard")

      assert redirected_to(conn) == ~p"/"
    end
  end

  describe "on_mount/4" do
    test "carrega o usuário da sessão", %{usuario: usuario} do
      {:cont, socket} =
        UsuarioAtual.on_mount(
          :default,
          %{},
          %{"usuario_autenticado_id" => usuario.id},
          %Phoenix.LiveView.Socket{}
        )

      assert socket.assigns.usuario_atual == usuario
    end

    test "interrompe a montagem e redireciona sem sessão autenticada" do
      socket = %Phoenix.LiveView.Socket{
        assigns: %{__changed__: %{}, flash: %{}},
        private: %{live_temp: %{}}
      }

      assert {:halt, socket} = UsuarioAtual.on_mount(:default, %{}, %{}, socket)
      assert socket.redirected == {:redirect, %{to: ~p"/", status: 302}}
      assert Phoenix.Flash.get(socket.assigns.flash, :error) =~ "Entre na sua conta"
    end
  end
end
