defmodule NexoFocoWeb.SalaControllerTest do
  use NexoFocoWeb.ConnCase

  describe "GET /salas" do
    test "mostra Minhas salas ativo no menu", %{conn: conn} do
      html = conn |> get(~p"/salas") |> html_response(200)

      assert html =~ "NexoFoco · Minhas salas"
      assert html =~ ~s(class="nav-item active" href="/salas")
    end
  end

  describe "GET /criar" do
    test "mostra o formulário de criação", %{conn: conn} do
      html = conn |> get(~p"/criar") |> html_response(200)

      assert html =~ ~s(id="form-criar")
    end
  end

  describe "GET /entrar" do
    test "mostra o formulário do código", %{conn: conn} do
      html = conn |> get(~p"/entrar") |> html_response(200)

      assert html =~ ~s(id="form-codigo")
    end
  end

  describe "GET /sala" do
    test "mostra o lobby e as janelas de confirmação da sala", %{conn: conn} do
      html = conn |> get(~p"/sala?codigo=NX4K7Q") |> html_response(200)

      assert html =~ ~s(id="tela-lobby")
      assert html =~ ~s(id="modal-encerrar")
    end
  end
end
