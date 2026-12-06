defmodule NexoFocoWeb.SalaControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures

  setup %{conn: conn} do
    %{conn: init_test_session(conn, usuario_autenticado_id: usuario_fixture().id)}
  end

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

  describe "GET /salas/:codigo" do
    setup do
      %{sala: sala_fixture(nome: "Estruturas de Dados", codigo: "ED5B9T", foco_min: 50)}
    end

    test "mostra a sala do banco com o lobby e as janelas de confirmação", %{conn: conn} do
      html = conn |> get(~p"/salas/ED5B9T") |> html_response(200)

      assert html =~ "NexoFoco · Estruturas de Dados"
      assert html =~ ~s(id="dados-sala")
      assert html =~ ~s(data-codigo="ED5B9T")
      assert html =~ ~s(data-foco="50")
      assert html =~ ~s(id="tela-lobby")
      assert html =~ ~s(id="modal-encerrar")
    end

    test "aceita o código em minúsculas", %{conn: conn} do
      assert conn |> get(~p"/salas/ed5b9t") |> html_response(200) =~ ~s(data-codigo="ED5B9T")
    end

    test "código inexistente volta para Entrar com um aviso", %{conn: conn} do
      conn = get(conn, ~p"/salas/ZZZZZZ")

      assert redirected_to(conn) == ~p"/entrar"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Sala não encontrada"

      aviso =
        conn
        |> get(~p"/entrar")
        |> html_response(200)
        |> LazyHTML.from_document()
        |> LazyHTML.query("#flash-group #flash-error.notice.warning[role=alert] p")

      assert LazyHTML.text(aviso) =~ "Sala não encontrada"
    end
  end

  describe "GET /sala (ponte para os formulários antigos)" do
    test "com código, redireciona para /salas/:codigo", %{conn: conn} do
      conn = get(conn, ~p"/sala?codigo=NX4K7Q")

      assert redirected_to(conn) == ~p"/salas/NX4K7Q"
    end

    test "com os dados de Criar sala, mostra a sala sem código", %{conn: conn} do
      html =
        conn
        |> get(~p"/sala?nome=Física I&tema=Estudo em grupo&foco=30&intervalo=5&ciclos=3")
        |> html_response(200)

      assert html =~ "NexoFoco · Física I"
      assert html =~ ~s(data-foco="30")
      refute html =~ "data-codigo"
    end

    test "sem nada, volta para Entrar", %{conn: conn} do
      assert conn |> get(~p"/sala") |> redirected_to() == ~p"/entrar"
    end
  end
end
