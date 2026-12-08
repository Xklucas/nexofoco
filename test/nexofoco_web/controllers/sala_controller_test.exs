defmodule NexoFocoWeb.SalaControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures
  import NexoFoco.SessoesFixtures

  alias NexoFoco.Repo
  alias NexoFoco.SalaAoVivo
  alias NexoFoco.Salas.Sala
  alias NexoFocoWeb.Presence

  # As páginas de salas exigem login: aqui é a Ana, posta na sessão do navegador
  setup %{conn: conn} do
    ana = usuario_fixture(nome: "Ana Souza")
    %{conn: init_test_session(conn, usuario_autenticado_id: ana.id), ana: ana}
  end

  describe "GET /salas" do
    test "mostra Minhas salas ativo no menu", %{conn: conn} do
      html = conn |> get(~p"/salas") |> html_response(200)

      assert html =~ "NexoFoco · Minhas salas"
      assert html =~ ~s(class="nav-item active" href="/salas")
    end

    test "o menu mostra quantas salas a pessoa tem, e nada quando não tem", ctx do
      contagem = fn ->
        ctx.conn
        |> get(~p"/salas")
        |> html_response(200)
        |> LazyHTML.from_document()
        |> LazyHTML.query("#total-salas")
        |> LazyHTML.text()
      end

      assert contagem.() == ""

      # Uma sala que a Ana criou e uma em que ela estudou; a da Bia sozinha não conta
      bia = usuario_fixture()
      sala_fixture(anfitriao: ctx.ana)
      sessao_fixture(sala_fixture(anfitriao: bia), participantes: [ctx.ana.id])
      sala_fixture(anfitriao: bia)

      assert contagem.() == "2"
    end

    test "para quem ainda não tem salas, mostra o estado vazio", %{conn: conn} do
      pagina = conn |> get(~p"/salas") |> html_response(200) |> LazyHTML.from_document()

      assert pagina |> LazyHTML.query("#salas-vazio:not(.escondido) h3") |> LazyHTML.text() ==
               "Você ainda não tem salas"

      assert pagina |> LazyHTML.query("#lista-salas .room-card") |> Enum.empty?()
    end

    test "mostra as salas que a pessoa criou e as em que estudou, e não as dos outros", ctx do
      bia = usuario_fixture(nome: "Bia Lima")
      sala_fixture(nome: "Física I", anfitriao: ctx.ana, codigo: "FS3K7A")
      leitura = sala_fixture(nome: "Leitura & café", anfitriao: bia, codigo: "LC2W8M")
      sessao_fixture(leitura, participantes: [bia.id, ctx.ana.id])
      sala_fixture(nome: "Sala de outra pessoa", anfitriao: bia)

      pagina = ctx.conn |> get(~p"/salas") |> html_response(200) |> LazyHTML.from_document()
      cartoes = LazyHTML.query(pagina, "#lista-salas .room-card")

      nomes = for cartao <- cartoes, do: cartao |> LazyHTML.query("h3") |> LazyHTML.text()
      assert Enum.sort(nomes) == ["Física I", "Leitura & café"]

      links = cartoes |> LazyHTML.query("a.room-arrow") |> LazyHTML.attribute("href")
      assert Enum.sort(links) == ["/salas/FS3K7A", "/salas/LC2W8M"]

      # Na sala da Bia estudaram as duas: a anfitriã aparece primeiro
      leitura = cartao(cartoes, "Leitura & café")
      avatares = for avatar <- LazyHTML.query(leitura, ".avatar"), do: LazyHTML.text(avatar)
      assert avatares == ["BL", "AS"]

      assert leitura |> LazyHTML.query(".avatar-stack > span:last-child") |> LazyHTML.text() ==
               "2 pessoas"

      # O aviso de vazio fica escondido; o salas.js o mostra se o filtro não achar nada
      assert pagina |> LazyHTML.query("#salas-vazio.escondido") |> Enum.count() == 1
    end

    test "a sala com a sessão em andamento aparece em Em sessão", ctx do
      sala = sala_fixture(anfitriao: ctx.ana)
      start_supervised!({SalaAoVivo, sala: sala})
      :ok = SalaAoVivo.marcar_pronto(sala.codigo, ctx.ana.id, true)
      :ok = SalaAoVivo.comecar(sala.codigo, ctx.ana.id, [])

      pagina = ctx.conn |> get(~p"/salas") |> html_response(200) |> LazyHTML.from_document()
      badge = LazyHTML.query(pagina, "#lista-salas .room-card.sala-ao-vivo .badge")

      assert LazyHTML.text(badge) == "Em sessão"
    end

    # O processo da sala para no fim de cada sessão: o que fica é a sessão gravada
    test "a sala com sessão gravada e sem processo aberto aparece em Concluída", ctx do
      sala = sala_fixture(anfitriao: ctx.ana)
      sessao_fixture(sala, participantes: [ctx.ana.id])

      pagina = ctx.conn |> get(~p"/salas") |> html_response(200) |> LazyHTML.from_document()
      badge = LazyHTML.query(pagina, "#lista-salas .room-card.sala-concluida .badge")

      assert LazyHTML.text(badge) == "Concluída"
    end

    # Quem abre a sala depois do fim da sessão (pelo "Voltar" do navegador, saindo do
    # resumo, ou pelo cartão) abre o lobby de novo, e o processo fica aberto depois
    # que a pessoa sai. Um lobby vazio não esconde que a sala já teve sessão.
    test "a sala com sessão gravada e o lobby aberto, mas vazio, continua em Concluída", ctx do
      sala = sala_fixture(anfitriao: ctx.ana)
      sessao_fixture(sala, participantes: [ctx.ana.id])
      start_supervised!({SalaAoVivo, sala: sala})

      pagina = ctx.conn |> get(~p"/salas") |> html_response(200) |> LazyHTML.from_document()
      badge = LazyHTML.query(pagina, "#lista-salas .room-card.sala-concluida .badge")

      assert LazyHTML.text(badge) == "Concluída"
    end

    test "a sala com alguém esperando no lobby aparece em No lobby", ctx do
      sala = sala_fixture(anfitriao: ctx.ana)
      sessao_fixture(sala, participantes: [ctx.ana.id])
      start_supervised!({SalaAoVivo, sala: sala})
      {:ok, _ref} = Presence.entrar(sala.codigo, ctx.ana)

      pagina = ctx.conn |> get(~p"/salas") |> html_response(200) |> LazyHTML.from_document()
      badge = LazyHTML.query(pagina, "#lista-salas .room-card.sala-lobby .badge")

      assert LazyHTML.text(badge) == "No lobby"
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

    test "carrega o comum.js antes do script da página", %{conn: conn} do
      html = conn |> get(~p"/salas/nova") |> html_response(200)

      assert html =~ ~r{src="/js/comum.js".*src="/js/criar.js"}s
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

  defp cartao(cartoes, nome) do
    Enum.find(cartoes, fn cartao -> cartao |> LazyHTML.query("h3") |> LazyHTML.text() == nome end)
  end

  # Entrar por código: test/nexofoco_web/controllers/entrada_controller_test.exs
  # A sala em si (/salas/:codigo) é a LiveView SalaLive: test/nexofoco_web/live/sala_live_test.exs
end
