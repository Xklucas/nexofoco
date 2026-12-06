defmodule NexoFocoWeb.EstatisticaControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures

  describe "GET /estatisticas" do
    test "mostra Estatísticas ativo no menu e sem script próprio", %{conn: conn} do
      html =
        conn
        |> init_test_session(usuario_autenticado_id: usuario_fixture().id)
        |> get(~p"/estatisticas")
        |> html_response(200)

      assert html =~ ~s(class="nav-item active" href="/estatisticas")
      assert html =~ ~s(src="/js/comum.js")
      refute html =~ ~r{src="/js/(?!comum)[a-z]+\.js"}
    end
  end
end
