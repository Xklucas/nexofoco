defmodule NexoFocoWeb.ConfiguracaoControllerTest do
  use NexoFocoWeb.ConnCase

  describe "GET /configuracoes" do
    test "mostra o formulário do perfil com Configurações ativo no menu", %{conn: conn} do
      html = conn |> get(~p"/configuracoes") |> html_response(200)

      assert html =~ ~s(id="form-perfil")
      assert html =~ ~s(class="nav-item active" href="/configuracoes")
    end
  end
end
