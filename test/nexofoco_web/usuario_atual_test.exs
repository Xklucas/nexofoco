defmodule NexoFocoWeb.UsuarioAtualTest do
  use NexoFocoWeb.ConnCase, async: true

  import NexoFoco.ContasFixtures

  alias NexoFocoWeb.UsuarioAtual

  setup do
    # O primeiro usuário criado é o do modo demonstração
    %{demonstracao: usuario_fixture(nome: "Lucas Góes"), outro: usuario_fixture()}
  end

  describe "plug" do
    test "sem nada na sessão, usa o usuário de demonstração", %{conn: conn} = ctx do
      conn = get(conn, ~p"/dashboard")

      assert conn.assigns.usuario_atual.id == ctx.demonstracao.id
    end

    test "?como=ID troca o usuário e guarda na sessão", %{conn: conn} = ctx do
      conn = get(conn, ~p"/dashboard?como=#{ctx.outro.id}")

      assert conn.assigns.usuario_atual.id == ctx.outro.id
      assert get_session(conn, :usuario_id) == ctx.outro.id

      # A próxima página, sem ?como, continua com o mesmo usuário
      conn = conn |> recycle() |> get(~p"/salas")
      assert conn.assigns.usuario_atual.id == ctx.outro.id
    end

    test "ignora ?como que não é um id", %{conn: conn} = ctx do
      conn = get(conn, ~p"/dashboard?como=abc")

      assert conn.assigns.usuario_atual.id == ctx.demonstracao.id
      assert get_session(conn, :usuario_id) == nil
    end

    test "id que não existe cai no usuário de demonstração", %{conn: conn} = ctx do
      conn = get(conn, ~p"/dashboard?como=-1")

      assert conn.assigns.usuario_atual.id == ctx.demonstracao.id
    end
  end

  describe "on_mount/4" do
    test "usa o usuario_id da sessão", ctx do
      {:cont, socket} =
        UsuarioAtual.on_mount(
          :default,
          %{},
          %{"usuario_id" => ctx.outro.id},
          %Phoenix.LiveView.Socket{}
        )

      assert socket.assigns.usuario_atual.id == ctx.outro.id
    end

    test "sem usuario_id na sessão, usa o usuário de demonstração", ctx do
      {:cont, socket} = UsuarioAtual.on_mount(:default, %{}, %{}, %Phoenix.LiveView.Socket{})

      assert socket.assigns.usuario_atual.id == ctx.demonstracao.id
    end
  end
end
