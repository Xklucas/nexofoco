defmodule NexoFocoWeb.DashboardControllerTest do
  use NexoFocoWeb.ConnCase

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
  end
end
