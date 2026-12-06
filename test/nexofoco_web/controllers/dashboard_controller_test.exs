defmodule NexoFocoWeb.DashboardControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures
  import NexoFoco.SessoesFixtures

  # Toda página precisa de um @usuario_atual: aqui é a Ana, posta na sessão do navegador
  setup %{conn: conn} do
    ana = usuario_fixture(nome: "Ana Souza")
    %{conn: init_test_session(conn, usuario_autenticado_id: ana.id), ana: ana}
  end

  describe "GET /dashboard" do
    test "mostra a visão geral com Visão geral ativo no menu", %{conn: conn} do
      html = conn |> get(~p"/dashboard") |> html_response(200)

      assert html =~ "NexoFoco · Visão geral"
      assert html =~ ~s(id="sidebar")
      assert html =~ ~s(class="nav-item active" href="/dashboard")
    end

    test "carrega o comum.js antes do script da página", %{conn: conn} do
      html = conn |> get(~p"/dashboard") |> html_response(200)

      assert html =~ ~r{src="/js/comum.js".*src="/js/entrar.js"}s
    end

    test "mostra as três sessões mais recentes, com link para o resumo", %{conn: conn, ana: ana} do
      sala = sala_fixture()

      [mais_antiga | recentes] =
        for dia <- 1..4 do
          inicio = DateTime.new!(Date.new!(2026, 11, dia), ~T[18:00:00], "Etc/UTC")

          sessao_fixture(sala,
            participantes: [ana.id],
            iniciada_em: inicio,
            encerrada_em: DateTime.add(inicio, 1, :hour)
          )
        end

      html = conn |> get(~p"/dashboard") |> html_response(200)

      for sessao <- recentes do
        assert html =~ ~s(href="/historico/#{sessao.id}")
      end

      refute html =~ ~s(href="/historico/#{mais_antiga.id}")
    end

    test "sem sessões, avisa que elas aparecem ali", %{conn: conn} do
      html = conn |> get(~p"/dashboard") |> html_response(200)

      assert html =~ "Suas sessões de estudo aparecem aqui quando terminarem."
    end
  end
end
