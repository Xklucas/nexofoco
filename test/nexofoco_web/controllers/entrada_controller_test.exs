defmodule NexoFocoWeb.EntradaControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures

  # Entrar numa sala exige login: aqui é a Ana, posta na sessão do navegador
  setup %{conn: conn} do
    ana = usuario_fixture(nome: "Ana Souza")
    %{conn: init_test_session(conn, usuario_autenticado_id: ana.id)}
  end

  describe "GET /entrar" do
    test "mostra o formulário do código, que envia POST /entrar", %{conn: conn} do
      html = conn |> get(~p"/entrar") |> html_response(200)

      assert html =~ "NexoFoco · Entrar em uma sala"
      assert html =~ ~s(class="nav-item active" href="/salas")
      assert html =~ ~r{<form[^>]*action="/entrar"[^>]*method="post"}
      assert html =~ ~s(id="form-codigo")
      assert html =~ ~s(name="_csrf_token")
      assert html =~ ~s(name="entrada[codigo]")
    end
  end

  describe "POST /entrar" do
    setup do
      %{sala: sala_fixture(nome: "Revisão de Cálculo II", codigo: "NX4K7Q")}
    end

    test "com o código certo, abre a sala", %{conn: conn} do
      conn = post(conn, ~p"/entrar", entrada: %{codigo: "NX4K7Q"})

      assert redirected_to(conn) == ~p"/salas/NX4K7Q"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "Revisão de Cálculo II"
    end

    test "aceita letras minúsculas e espaços", %{conn: conn} do
      conn = post(conn, ~p"/entrar", entrada: %{codigo: " nx4k 7q "})

      assert redirected_to(conn) == ~p"/salas/NX4K7Q"
    end

    test "com um código que não existe, volta ao formulário com o aviso", %{conn: conn} do
      conn = post(conn, ~p"/entrar", entrada: %{codigo: "ZZZZZZ"})
      pagina = conn |> html_response(200) |> LazyHTML.from_document()

      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Sala não encontrada"
      # O aviso aparece na própria página, no flash do layout, junto com o formulário
      aviso = LazyHTML.query(pagina, "#flash-group #flash-error.notice.warning[role=alert] p")
      assert LazyHTML.text(aviso) =~ "Sala não encontrada"
      assert pagina |> LazyHTML.query("#form-codigo") |> Enum.count() == 1
    end

    test "com o campo vazio, também volta com o aviso", %{conn: conn} do
      conn = post(conn, ~p"/entrar", entrada: %{codigo: ""})

      assert html_response(conn, 200) =~ ~s(id="form-codigo")
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Sala não encontrada"
    end
  end
end
