defmodule NexoFocoWeb.EstatisticaControllerTest do
  use NexoFocoWeb.ConnCase

  describe "GET /estatisticas" do
    test "mostra Estatísticas ativo no menu e sem script próprio", %{conn: conn} do
      html = conn |> get(~p"/estatisticas") |> html_response(200)

      assert html =~ ~s(class="nav-item active" href="/estatisticas")
      assert html =~ ~s(src="/js/comum.js")
      refute html =~ ~r{src="/js/(?!comum)[a-z]+\.js"}
    end
  end
end
