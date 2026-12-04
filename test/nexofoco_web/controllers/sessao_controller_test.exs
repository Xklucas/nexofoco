defmodule NexoFocoWeb.SessaoControllerTest do
  use NexoFocoWeb.ConnCase

  describe "GET /historico" do
    test "mostra Histórico ativo no menu", %{conn: conn} do
      html = conn |> get(~p"/historico") |> html_response(200)

      assert html =~ "NexoFoco · Histórico"
      assert html =~ ~s(class="nav-item active" href="/historico")
    end
  end

  describe "GET /resumo" do
    test "mostra o resumo da sessão", %{conn: conn} do
      html = conn |> get(~p"/resumo") |> html_response(200)

      assert html =~ ~s(id="minhas-metas")
    end
  end
end
