defmodule NexoFocoWeb.SalaControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures

  alias NexoFoco.Repo
  alias NexoFoco.Salas.Sala

  # As telas de salas são internas: sem uma sessão autenticada, redirecionam para "/"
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

  describe "GET /salas/nova" do
    test "mostra o formulário que envia POST /salas", %{conn: conn} do
      html = conn |> get(~p"/salas/nova") |> html_response(200)

      assert html =~ "NexoFoco · Criar sala"
      assert html =~ ~s(class="nav-item active" href="/salas")
      assert html =~ ~r{<form[^>]*action="/salas"[^>]*method="post"}
      assert html =~ ~s(name="_csrf_token")
      assert html =~ ~s(id="form-criar")
    end

    test "abre com o ritmo Clássico e sem erros", %{conn: conn} do
      html = conn |> get(~p"/salas/nova") |> html_response(200)

      assert html =~ ~s(name="sala[foco_min]" type="number" min="1" max="120" value="25")
      assert html =~ ~s(name="sala[intervalo_min]" type="number" min="1" max="30" value="5")
      assert html =~ ~s(name="sala[ciclos]" value="4")
      refute html =~ ~s(id="aviso-erros")
    end
  end

  describe "POST /salas" do
    setup %{conn: conn} do
      ana = usuario_fixture(nome: "Ana Souza")
      %{conn: init_test_session(conn, usuario_autenticado_id: ana.id), ana: ana}
    end

    test "grava a sala com a pessoa como anfitriã e abre a sala pelo código", ctx do
      conn = post(ctx.conn, ~p"/salas", sala: atributos_de_sala(nome: "Física I", ciclos: 3))

      sala = Repo.get_by!(Sala, nome: "Física I")
      assert sala.anfitriao_id == ctx.ana.id
      assert sala.ciclos == 3
      assert redirected_to(conn) == ~p"/salas/#{sala.codigo}"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ sala.codigo
    end

    test "ignora código e anfitrião enviados pelo formulário", ctx do
      outra = usuario_fixture()
      params = atributos_de_sala(codigo: "AAAAAA", anfitriao_id: outra.id)

      post(ctx.conn, ~p"/salas", sala: params)

      sala = Repo.get_by!(Sala, anfitriao_id: ctx.ana.id)
      assert sala.codigo != "AAAAAA"
    end

    test "com dados inválidos, volta ao formulário com os erros e não grava", ctx do
      params = atributos_de_sala(nome: "", foco_min: 0, intervalo_min: 45)

      html = ctx.conn |> post(~p"/salas", sala: params) |> html_response(200)

      assert html =~ ~s(id="aviso-erros")
      assert html =~ ~s(<span class="field-error" id="erro-nome">Dê um nome para a sala.</span>)
      assert html =~ "O foco deve ter de 1 a 120 minutos."
      assert html =~ "O intervalo deve ter de 1 a 30 minutos."
      # O que a pessoa digitou continua nos campos
      assert html =~ ~s(value="45")
      assert Repo.aggregate(Sala, :count) == 0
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

  describe "GET /sala (ponte para o formulário antigo de entrar)" do
    test "com código, redireciona para /salas/:codigo", %{conn: conn} do
      conn = get(conn, ~p"/sala?codigo=NX4K7Q")

      assert redirected_to(conn) == ~p"/salas/NX4K7Q"
    end

    test "sem código, volta para Entrar", %{conn: conn} do
      assert conn |> get(~p"/sala") |> redirected_to() == ~p"/entrar"
    end
  end
end
