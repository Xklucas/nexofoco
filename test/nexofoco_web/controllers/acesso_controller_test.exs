defmodule NexoFocoWeb.AcessoControllerTest do
  use NexoFocoWeb.ConnCase

  describe "GET /" do
    test "mostra a tela de acesso com o título padrão", %{conn: conn} do
      html = conn |> get(~p"/") |> html_response(200)

      assert html =~ ~s(id="form-acesso")
      assert html =~ "NexoFoco · Seu ritmo, em boa companhia"
    end

    test "não usa a casca das páginas internas", %{conn: conn} do
      html = conn |> get(~p"/") |> html_response(200)

      refute html =~ ~s(id="sidebar")
    end
  end
end
