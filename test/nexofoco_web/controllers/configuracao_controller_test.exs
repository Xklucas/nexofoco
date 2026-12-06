defmodule NexoFocoWeb.ConfiguracaoControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures

  describe "GET /configuracoes" do
    test "mostra o formulário do perfil com Configurações ativo no menu", %{conn: conn} do
      html =
        conn
        |> init_test_session(usuario_autenticado_id: usuario_fixture().id)
        |> get(~p"/configuracoes")
        |> html_response(200)

      assert html =~ ~s(id="form-perfil")
      assert html =~ ~s(class="nav-item active" href="/configuracoes")
    end
  end
end
