defmodule NexoFocoWeb.SalaLiveTest do
  use NexoFocoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures

  alias NexoFoco.SalaAoVivo
  alias NexoFoco.Sessoes
  alias NexoFocoWeb.Presence
  alias Phoenix.Socket.Broadcast

  # Cada teste usa uma sala com código sorteado. A saída da presença é assíncrona,
  # então uma sala com código fixo poderia ainda ter alguém do teste anterior.
  setup do
    ana = usuario_fixture(nome: "Ana Souza", cor: "peach")
    bia = usuario_fixture(nome: "Bia Lima", cor: "purple")
    sala = sala_fixture(nome: "Estruturas de Dados", foco_min: 50, anfitriao: ana)

    # A primeira aba abre o processo da sala no DynamicSupervisor da aplicação, que
    # não morre com o teste
    on_exit(fn -> fechar_sala(sala.codigo) end)

    %{ana: ana, bia: bia, sala: sala}
  end

  defp fechar_sala(codigo) do
    if pid = SalaAoVivo.buscar(codigo) do
      DynamicSupervisor.terminate_child(NexoFoco.SalaAoVivo.Supervisor, pid)
    end
  end

  # Uma aba de `usuario` aberta na sala
  defp abrir_aba(usuario, sala) do
    {:ok, view, _html} =
      build_conn()
      |> init_test_session(usuario_autenticado_id: usuario.id)
      |> live(~p"/salas/#{sala.codigo}")

    view
  end

  # Fecha a aba como o navegador faria: o processo da LiveView termina
  defp fechar_aba(view), do: GenServer.stop(view.pid)

  # As entradas e saídas chegam por mensagem, depois que a aba abre ou fecha. Quem
  # está inscrito recebe o aviso junto com as LiveViews, então esperar por ele aqui
  # garante que as outras abas já foram avisadas.
  defp esperar_entrada(usuario) do
    chave = to_string(usuario.id)
    assert_receive %Broadcast{event: "presence_diff", payload: %{joins: %{^chave => _}}}
  end

  defp esperar_saida(usuario) do
    chave = to_string(usuario.id)
    assert_receive %Broadcast{event: "presence_diff", payload: %{leaves: %{^chave => _}}}
  end

  describe "abrir a sala" do
    test "mostra a sala do banco, com o lobby e as janelas de confirmação", ctx do
      view = abrir_aba(ctx.ana, ctx.sala)

      assert page_title(view) =~ "Estruturas de Dados"
      assert has_element?(view, "#codigo-sala", ctx.sala.codigo)
      assert has_element?(view, "#config-foco", "50 min")
      assert has_element?(view, "#tela-lobby")
      assert has_element?(view, "#modal-encerrar")
    end

    test "aceita o código em minúsculas", ctx do
      {:ok, view, _html} =
        build_conn()
        |> init_test_session(usuario_autenticado_id: ctx.ana.id)
        |> live(~p"/salas/#{String.downcase(ctx.sala.codigo)}")

      assert has_element?(view, "#codigo-sala", ctx.sala.codigo)
    end

    test "código inexistente volta para Entrar com um aviso", ctx do
      conn = init_test_session(build_conn(), usuario_autenticado_id: ctx.ana.id)

      assert {:error, {:redirect, %{to: "/entrar"}}} = resultado = live(conn, ~p"/salas/ZZZZZZ")

      {:ok, conn} = follow_redirect(resultado, conn)

      aviso =
        conn
        |> html_response(200)
        |> LazyHTML.from_document()
        |> LazyHTML.query("#flash-group #flash-error.notice.warning[role=alert] p")

      assert LazyHTML.text(aviso) =~ "Sala não encontrada"
    end

    test "sem login, volta para a tela de acesso", ctx do
      assert {:error, {:redirect, %{to: "/"}}} = live(build_conn(), ~p"/salas/#{ctx.sala.codigo}")
    end
  end

  describe "participantes" do
    test "a pessoa da aba aparece como \"(você)\", com o papel dela", ctx do
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      view_bia = abrir_aba(ctx.bia, ctx.sala)

      assert has_element?(view_ana, "#presente-lobby-#{ctx.ana.id}", "(você)")
      assert has_element?(view_ana, "#presente-lobby-#{ctx.ana.id}", "Anfitrião")
      assert has_element?(view_ana, "#metas-de-#{ctx.ana.id}", "Anfitrião")

      assert has_element?(view_bia, "#presente-lobby-#{ctx.bia.id}", "(você)")
      assert has_element?(view_bia, "#presente-lobby-#{ctx.bia.id}", "Participante")
      assert has_element?(view_bia, "#metas-de-#{ctx.bia.id}", "Participante")
      refute has_element?(view_bia, "#presente-lobby-#{ctx.ana.id}", "(você)")
    end

    test "quem entra aparece para quem já estava, sem recarregar", ctx do
      Presence.inscrever(ctx.sala.codigo)
      view_ana = abrir_aba(ctx.ana, ctx.sala)

      assert has_element?(view_ana, "#total-presentes-lobby", "1 presente")
      refute has_element?(view_ana, "#presente-lobby-#{ctx.bia.id}")

      view_bia = abrir_aba(ctx.bia, ctx.sala)
      esperar_entrada(ctx.bia)

      # Nas duas listas: a do lobby e a da sessão ao vivo
      assert has_element?(view_ana, "#presente-lobby-#{ctx.bia.id}", "Bia Lima")
      assert has_element?(view_ana, "#presente-ao-vivo-#{ctx.bia.id}", "Bia Lima")
      assert has_element?(view_ana, "#total-presentes-lobby", "2 presentes")
      assert has_element?(view_ana, "#total-presentes-ao-vivo", "2")

      # Quem chega já vê quem estava
      assert has_element?(view_bia, "#presente-lobby-#{ctx.ana.id}", "Ana Souza")
    end

    test "quem sai some da lista de quem fica", ctx do
      Presence.inscrever(ctx.sala.codigo)
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      view_bia = abrir_aba(ctx.bia, ctx.sala)
      esperar_entrada(ctx.bia)
      assert has_element?(view_ana, "#presente-lobby-#{ctx.bia.id}")

      fechar_aba(view_bia)
      esperar_saida(ctx.bia)

      refute has_element?(view_ana, "#presente-lobby-#{ctx.bia.id}")
      refute has_element?(view_ana, "#presente-ao-vivo-#{ctx.bia.id}")
      assert has_element?(view_ana, "#total-presentes-lobby", "1 presente")
    end

    test "a mesma pessoa em duas abas aparece uma vez e só sai ao fechar a última", ctx do
      Presence.inscrever(ctx.sala.codigo)
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      primeira_aba = abrir_aba(ctx.bia, ctx.sala)
      esperar_entrada(ctx.bia)
      segunda_aba = abrir_aba(ctx.bia, ctx.sala)
      esperar_entrada(ctx.bia)

      assert has_element?(view_ana, "#total-presentes-lobby", "2 presentes")

      fechar_aba(primeira_aba)
      esperar_saida(ctx.bia)

      assert has_element?(view_ana, "#presente-lobby-#{ctx.bia.id}")
      assert has_element?(view_ana, "#total-presentes-lobby", "2 presentes")

      fechar_aba(segunda_aba)
      esperar_saida(ctx.bia)

      refute has_element?(view_ana, "#presente-lobby-#{ctx.bia.id}")
      assert has_element?(view_ana, "#total-presentes-lobby", "1 presente")
    end

    test "a primeira carga, antes de conectar, já traz a linha de quem abriu", ctx do
      html =
        build_conn()
        |> init_test_session(usuario_autenticado_id: ctx.bia.id)
        |> get(~p"/salas/#{ctx.sala.codigo}")
        |> html_response(200)
        |> LazyHTML.from_document()

      assert html |> LazyHTML.query("#presente-lobby-#{ctx.bia.id}") |> LazyHTML.text() =~
               "(você)"

      assert html |> LazyHTML.query("#status-#{ctx.bia.id}") |> LazyHTML.text() =~ "Preparando"
    end
  end

  # Uma pessoa clica em "Estou pronto" (ou em "Pronto", para desmarcar)
  defp clicar_pronto(view), do: view |> element("#botao-pronto") |> render_click()

  # No fim da sessão, o processo da sala grava o resultado no banco. Ele roda fora do
  # teste (no DynamicSupervisor da aplicação), então precisa da permissão do teste para
  # usar a conexão dele com o banco, que desfaz tudo no fim do teste.
  defp permitir_banco(sala) do
    Ecto.Adapters.SQL.Sandbox.allow(NexoFoco.Repo, self(), SalaAoVivo.buscar(sala.codigo))
  end

  # Ana (a anfitriã) e Bia abrem a sala, as duas ficam prontas, e a Ana começa
  defp comecar_sessao(ctx, sala \\ nil) do
    sala = sala || ctx.sala
    view_ana = abrir_aba(ctx.ana, sala)
    permitir_banco(sala)
    view_bia = abrir_aba(ctx.bia, sala)
    clicar_pronto(view_ana)
    clicar_pronto(view_bia)
    view_ana |> element("#botao-comecar") |> render_click()
    {view_ana, view_bia}
  end

  # O valor de um atributo do elemento, como a página o recebeu
  defp atributo(view, seletor, nome) do
    [valor] =
      view
      |> element(seletor)
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.attribute(nome)

    valor
  end

  # O horário de fim da fase no processo da sala, como vai no data-fim
  defp fim_da_fase(sala) do
    sala.codigo
    |> SalaAoVivo.estado()
    |> Map.fetch!(:fase_fim)
    |> DateTime.to_unix(:millisecond)
    |> to_string()
  end

  defp adicionar_meta(view, titulo, form \\ "#form-meta-lobby") do
    view |> form(form, meta: %{titulo: titulo}) |> render_submit()
  end

  # As mudanças chegam às outras abas por mensagem do processo da sala, que avisa
  # antes de responder ao comando. Quando a aba que clicou termina, o aviso já está
  # na caixa de mensagens das outras, e elas o tratam antes da próxima pergunta do
  # teste.

  describe "\"Estou pronto\"" do
    test "marcar e desmarcar aparece para todos", ctx do
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      view_bia = abrir_aba(ctx.bia, ctx.sala)

      assert has_element?(view_ana, "#status-#{ctx.bia.id}.peach", "Preparando")
      assert has_element?(view_ana, "#contagem-prontos", "0 de 2 pessoas prontas")

      clicar_pronto(view_bia)

      for view <- [view_ana, view_bia] do
        assert has_element?(view, "#status-#{ctx.bia.id}.green", "Pronto")
        assert has_element?(view, "#status-#{ctx.ana.id}.peach", "Preparando")
        assert has_element?(view, "#contagem-prontos", "1 de 2 pessoas prontas")
      end

      assert has_element?(view_bia, "#botao-pronto.btn-soft", "Pronto")

      clicar_pronto(view_bia)

      assert has_element?(view_ana, "#status-#{ctx.bia.id}.peach", "Preparando")
      assert has_element?(view_bia, "#botao-pronto.btn-primary", "Estou pronto")
    end
  end

  describe "começar a sessão" do
    test "só o anfitrião tem o botão, que libera quando todos estão prontos", ctx do
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      view_bia = abrir_aba(ctx.bia, ctx.sala)

      refute has_element?(view_bia, "#botao-comecar")
      assert has_element?(view_bia, "#aguardando-anfitriao")
      assert has_element?(view_ana, "#botao-comecar[disabled]")

      clicar_pronto(view_ana)
      assert has_element?(view_ana, "#botao-comecar[disabled]")

      clicar_pronto(view_bia)
      assert has_element?(view_ana, "#contagem-prontos", "2 de 2 pessoas prontas")
      assert has_element?(view_ana, "#botao-comecar:not([disabled])")
    end

    test "o anfitrião começa e a sessão ao vivo aparece para todos", ctx do
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      view_bia = abrir_aba(ctx.bia, ctx.sala)
      clicar_pronto(view_ana)
      clicar_pronto(view_bia)

      assert has_element?(view_bia, "#tela-ao-vivo.escondido")

      view_ana |> element("#botao-comecar") |> render_click()

      for view <- [view_ana, view_bia] do
        assert has_element?(view, "#tela-lobby.escondido")
        assert has_element?(view, "#rodape-lobby.escondido")
        assert has_element?(view, "#tela-ao-vivo:not(.escondido)")
        assert has_element?(view, "#rodape-ao-vivo:not(.escondido)")
        assert_push_event(view, "atividade", %{texto: "Sessão iniciada."})
      end

      assert %SalaAoVivo{fase: :foco} = SalaAoVivo.estado(ctx.sala.codigo)
    end

    test "um participante não começa, mesmo mandando o evento sem o botão", ctx do
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      view_bia = abrir_aba(ctx.bia, ctx.sala)
      clicar_pronto(view_ana)
      clicar_pronto(view_bia)

      assert render_click(view_bia, "comecar", %{}) =~
               "Só o anfitrião pode começar ou encerrar a sessão."

      assert %SalaAoVivo{fase: :lobby} = SalaAoVivo.estado(ctx.sala.codigo)
    end

    test "com alguém se preparando, o anfitrião não começa", ctx do
      Presence.inscrever(ctx.sala.codigo)
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      _view_bia = abrir_aba(ctx.bia, ctx.sala)
      esperar_entrada(ctx.bia)
      clicar_pronto(view_ana)

      # O botão está desabilitado: o evento vai direto, como se alguém o forçasse
      assert render_click(view_ana, "comecar", %{}) =~ "Ainda tem gente se preparando."
      assert has_element?(view_ana, "#tela-lobby:not(.escondido)")
    end

    test "quem abre a sala com a sessão em andamento cai na sessão ao vivo", ctx do
      {:ok, _pid} = SalaAoVivo.abrir(ctx.sala)
      :ok = SalaAoVivo.marcar_pronto(ctx.sala.codigo, ctx.ana.id, true)
      :ok = SalaAoVivo.comecar(ctx.sala.codigo, ctx.ana.id, [])

      view_bia = abrir_aba(ctx.bia, ctx.sala)

      assert has_element?(view_bia, "#tela-ao-vivo:not(.escondido)")
      assert has_element?(view_bia, "#tela-lobby.escondido")
      assert atributo(view_bia, "#contagem", "data-fim") == fim_da_fase(ctx.sala)
    end
  end

  describe "metas" do
    test "a meta nova aparece em Minhas metas e conta para todos", ctx do
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      view_bia = abrir_aba(ctx.bia, ctx.sala)

      assert has_element?(view_bia, "#metas-lobby", "Nenhuma meta ainda.")

      adicionar_meta(view_bia, "  Ler o capítulo 3  ")

      [meta] = SalaAoVivo.estado(ctx.sala.codigo).metas
      assert has_element?(view_bia, "#meta-lobby-#{meta.id}", "Ler o capítulo 3")
      assert has_element?(view_bia, "#meta-ao-vivo-#{meta.id}", "Ler o capítulo 3")
      assert has_element?(view_bia, "#contagem-metas-lobby", "0/1")
      refute has_element?(view_bia, "#metas-lobby", "Nenhuma meta ainda.")
      # O sala.js limpa o campo com este aviso
      assert_push_event(view_bia, "meta_adicionada", %{})

      # As metas da Bia não entram em Minhas metas da Ana, mas contam para o grupo
      refute has_element?(view_ana, "#meta-lobby-#{meta.id}")
      assert has_element?(view_ana, "#metas-de-#{ctx.bia.id}", "Participante · 0/1 metas")
      assert has_element?(view_ana, "#metas-grupo", "0 / 1")
    end

    test "uma meta vazia mostra o erro e não entra na sala", ctx do
      view = abrir_aba(ctx.bia, ctx.sala)

      adicionar_meta(view, "   ")

      assert has_element?(view, "#erro-meta-lobby", "Escreva a meta antes de adicionar.")
      assert has_element?(view, "#nova-meta-lobby.invalido")
      assert SalaAoVivo.estado(ctx.sala.codigo).metas == []

      # A próxima meta que dá certo tira o erro
      adicionar_meta(view, "Resumo")
      refute has_element?(view, "#nova-meta-lobby.invalido")
      assert has_element?(view, "#erro-meta-lobby:empty")
    end

    test "marcar e remover a meta aparece para todos", ctx do
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      view_bia = abrir_aba(ctx.bia, ctx.sala)
      adicionar_meta(view_bia, "Resumo")
      [meta] = SalaAoVivo.estado(ctx.sala.codigo).metas

      view_bia |> element("#meta-lobby-#{meta.id} input[type=checkbox]") |> render_click()

      assert has_element?(view_bia, "#meta-lobby-#{meta.id}.done input[checked]")
      assert has_element?(view_bia, "#legenda-metas", "1 de 1 metas concluídas")
      assert has_element?(view_bia, ~s(#barra-metas[style="width: 100%"]))
      assert has_element?(view_ana, "#metas-de-#{ctx.bia.id}", "1/1 metas")
      assert has_element?(view_ana, "#metas-grupo", "1 / 1")

      view_bia |> element("#meta-lobby-#{meta.id} button") |> render_click()

      refute has_element?(view_bia, "#meta-lobby-#{meta.id}")
      assert has_element?(view_ana, "#metas-grupo", "0 / 0")
    end

    test "ninguém mexe na meta de outra pessoa pela página", ctx do
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      view_bia = abrir_aba(ctx.bia, ctx.sala)
      adicionar_meta(view_bia, "Resumo")
      [meta] = SalaAoVivo.estado(ctx.sala.codigo).metas

      assert render_click(view_ana, "remover_meta", %{"id" => to_string(meta.id)}) =~
               "Essa meta não está mais na sala."

      render_click(view_ana, "marcar_meta", %{"id" => to_string(meta.id), "concluida" => "true"})

      assert SalaAoVivo.estado(ctx.sala.codigo).metas == [meta]
    end

    test "na sessão ao vivo, a meta concluída vai para a atividade de todos", ctx do
      view_ana = abrir_aba(ctx.ana, ctx.sala)
      view_bia = abrir_aba(ctx.bia, ctx.sala)
      clicar_pronto(view_ana)
      clicar_pronto(view_bia)
      view_ana |> element("#botao-comecar") |> render_click()

      # Na sessão ao vivo, a meta entra pelo formulário de lá e não tem botão de remover
      adicionar_meta(view_bia, "Lista 2", "#form-meta-ao-vivo")
      [meta] = SalaAoVivo.estado(ctx.sala.codigo).metas
      refute has_element?(view_bia, "#meta-ao-vivo-#{meta.id} button")

      view_bia |> element("#meta-ao-vivo-#{meta.id} input[type=checkbox]") |> render_click()

      for view <- [view_ana, view_bia] do
        assert_push_event(view, "atividade", %{texto: "Bia Lima concluiu uma meta."})
      end
    end
  end

  describe "relógio" do
    test "duas abas recebem o mesmo fim de fase, lido do processo da sala", ctx do
      {view_ana, view_bia} = comecar_sessao(ctx)
      fim = fim_da_fase(ctx.sala)

      for view <- [view_ana, view_bia] do
        assert atributo(view, "#contagem", "data-fim") == fim
        assert atributo(view, "#contagem", "data-pausada") == "false"
        # A fase e o nome da sala, para o título da aba
        assert atributo(view, "#contagem", "data-fase") == "foco"
        assert atributo(view, "#contagem", "data-nome-sala") == "Estruturas de Dados"
        # 50 minutos de foco
        assert atributo(view, "#contagem", "data-duracao") == "3000000"

        assert String.to_integer(atributo(view, "#contagem", "data-restante")) in 2_990_000..3_000_000

        assert has_element?(view, "#texto-fase", "Foco")
        assert has_element?(view, "#texto-ciclo", "Ciclo 1 de 4")
        assert has_element?(view, "#bolinhas-ciclos span:first-child.current")
      end
    end

    test "recarregar a página no meio do foco não reinicia o relógio", ctx do
      # Uma sala ligeira: um minuto dura 1 segundo, e o foco de 50 minutos, 50 segundos
      start_supervised!({SalaAoVivo, sala: ctx.sala, ms_por_minuto: 1_000})
      {view_ana, _view_bia} = comecar_sessao(ctx)
      view_ana |> element("#botao-pausar") |> render_click()
      fim = atributo(view_ana, "#contagem", "data-fim")
      restante = ctx.sala.codigo |> SalaAoVivo.estado() |> SalaAoVivo.restante_ms()

      # O F5: a aba fecha e abre de novo
      fechar_aba(view_ana)

      # A primeira carga já vem com o tempo do processo, e não com os 50:00 do começo
      relogio =
        build_conn()
        |> init_test_session(usuario_autenticado_id: ctx.ana.id)
        |> get(~p"/salas/#{ctx.sala.codigo}")
        |> html_response(200)
        |> LazyHTML.from_document()
        |> LazyHTML.query("#relogio")
        |> LazyHTML.text()

      assert relogio =~ ~r/^00:[45]\d$/

      view_ana = abrir_aba(ctx.ana, ctx.sala)
      assert atributo(view_ana, "#contagem", "data-fim") == fim
      assert atributo(view_ana, "#contagem", "data-restante") == to_string(restante)
      assert atributo(view_ana, "#contagem", "data-pausada") == "true"
    end

    test "pausar e retomar valem para todos", ctx do
      {view_ana, view_bia} = comecar_sessao(ctx)
      fim_antes = String.to_integer(atributo(view_ana, "#contagem", "data-fim"))

      view_bia |> element("#botao-pausar") |> render_click()

      for view <- [view_ana, view_bia] do
        assert atributo(view, "#contagem", "data-pausada") == "true"
        assert has_element?(view, "#texto-fase", "Pausado")
        assert has_element?(view, ~s(#botao-pausar[phx-click="retomar"]), "Retomar")
        assert_push_event(view, "atividade", %{texto: "Relógio pausado."})
      end

      view_ana |> element("#botao-pausar") |> render_click()

      for view <- [view_ana, view_bia] do
        assert atributo(view, "#contagem", "data-pausada") == "false"
        assert has_element?(view, "#texto-fase", "Foco")
        assert has_element?(view, ~s(#botao-pausar[phx-click="pausar"]), "Pausar")
        assert_push_event(view, "atividade", %{texto: "Relógio retomado."})
      end

      # O fim da fase foi empurrado pelo tempo parado
      assert String.to_integer(atributo(view_ana, "#contagem", "data-fim")) >= fim_antes
    end

    test "pular vale para todos", ctx do
      {view_ana, view_bia} = comecar_sessao(ctx)

      view_bia |> element("#confirmar-pular") |> render_click()

      for view <- [view_ana, view_bia] do
        assert has_element?(view, "#painel-relogio.on-break")
        assert has_element?(view, "#texto-fase", "Intervalo")
        assert has_element?(view, "#fase-relogio", "PAUSA")
        # 5 minutos de intervalo
        assert atributo(view, "#contagem", "data-duracao") == "300000"
        assert_push_event(view, "atividade", %{texto: "Fase pulada."})
        assert_push_event(view, "atividade", %{texto: "Intervalo iniciado."})
        # Alguém clicou: não é o tempo que acabou, então não há som nem notificação
        refute_push_event(view, "fim_da_fase", %{})
      end

      view_ana |> element("#confirmar-pular") |> render_click()

      for view <- [view_ana, view_bia] do
        assert has_element?(view, "#texto-ciclo", "Ciclo 2 de 4")
        assert has_element?(view, "#bolinhas-ciclos span:nth-child(1).complete")
        assert has_element?(view, "#bolinhas-ciclos span:nth-child(2).current")
        assert_push_event(view, "atividade", %{texto: "Ciclo 2 iniciado."})
      end

      assert %SalaAoVivo{fase: :foco, ciclo: 2, fases_puladas: 2} =
               SalaAoVivo.estado(ctx.sala.codigo)
    end

    test "a troca de fase pelo horário chega a todas as abas", ctx do
      # Um foco de 1 minuto que dura 60 ms, e um intervalo longo o bastante para o teste
      sala = sala_fixture(foco_min: 1, intervalo_min: 30, anfitriao: ctx.ana)
      on_exit(fn -> fechar_sala(sala.codigo) end)
      start_supervised!({SalaAoVivo, sala: sala, ms_por_minuto: 60})
      SalaAoVivo.inscrever(sala.codigo)

      {view_ana, view_bia} = comecar_sessao(ctx, sala)
      assert_receive {:sala_ao_vivo, :fase_mudou, %{fase: :intervalo}}, 1_000

      for view <- [view_ana, view_bia] do
        assert has_element?(view, "#texto-fase", "Intervalo")
        assert_push_event(view, "atividade", %{texto: "Intervalo iniciado."})
      end
    end

    test "o fim de cada fase pelo horário avisa todas as abas, até o fim da sessão", ctx do
      # Dois ciclos de foco e um intervalo de 1 minuto, que duram 60 ms cada
      sala =
        sala_fixture(
          nome: "Cálculo",
          foco_min: 1,
          intervalo_min: 1,
          ciclos: 2,
          anfitriao: ctx.ana
        )

      on_exit(fn -> fechar_sala(sala.codigo) end)
      start_supervised!({SalaAoVivo, sala: sala, ms_por_minuto: 60})

      {view_ana, view_bia} = comecar_sessao(ctx, sala)

      for view <- [view_ana, view_bia] do
        assert_push_event(
          view,
          "fim_da_fase",
          %{
            som: "intervalo",
            titulo: "Fim do foco",
            corpo: "Hora do intervalo de 1 min em Cálculo."
          },
          1_000
        )

        assert_push_event(
          view,
          "fim_da_fase",
          %{
            som: "foco",
            titulo: "Fim do intervalo",
            corpo: "Ciclo 2 de 2 em Cálculo: hora de voltar ao foco."
          },
          1_000
        )

        # O último aviso chega antes de a aba ir para o resumo
        assert_push_event(view, "fim_da_sessao", %{som: "fim", titulo: "Sessão concluída"}, 1_000)
        assert {"/historico/" <> _id, _flash} = assert_redirect(view, 1_000)
      end
    end

    test "fora da sessão, os comandos do relógio mostram um aviso", ctx do
      view = abrir_aba(ctx.ana, ctx.sala)

      assert render_click(view, "pausar", %{}) =~ "A sessão não está em andamento."
    end
  end

  describe "fim da sessão" do
    test "o anfitrião encerra: a sessão é gravada e todos vão para o resumo dela", ctx do
      {view_ana, view_bia} = comecar_sessao(ctx)
      adicionar_meta(view_bia, "Lista 2", "#form-meta-ao-vivo")
      [meta] = SalaAoVivo.estado(ctx.sala.codigo).metas
      view_bia |> element("#meta-ao-vivo-#{meta.id} input[type=checkbox]") |> render_click()
      pid = SalaAoVivo.buscar(ctx.sala.codigo)
      ref = Process.monitor(pid)

      view_ana |> element("#confirmar-encerrar") |> render_click()

      # O processo da sala para: quem entrar agora começa outra sessão, no lobby
      assert_receive {:DOWN, ^ref, :process, ^pid, :normal}

      [%{id: id}] = Sessoes.listar_sessoes(ctx.ana)
      caminho = ~p"/historico/#{id}"

      for view <- [view_ana, view_bia] do
        assert {^caminho, flash} = assert_redirect(view)
        assert flash["info"] =~ "Sessão encerrada."
        # Encerrar antes é um clique do anfitrião: sem o som do fim da sessão
        refute_push_event(view, "fim_da_sessao", %{})
      end

      sessao = Sessoes.buscar_sessao!(ctx.ana, id)
      assert %{motivo: "encerrada", ciclos_planejados: 4, ciclos_concluidos: 0} = sessao
      assert sessao.participantes |> Enum.map(& &1.id) |> Enum.sort() == [ctx.ana.id, ctx.bia.id]
      assert [%{titulo: "Lista 2", concluida: true, usuario_id: bia_id}] = sessao.metas
      assert bia_id == ctx.bia.id
    end

    test "o fim do último ciclo grava a sessão e leva todos ao resumo", ctx do
      sala = sala_fixture(ciclos: 1, anfitriao: ctx.ana)
      on_exit(fn -> fechar_sala(sala.codigo) end)
      {view_ana, view_bia} = comecar_sessao(ctx, sala)

      view_ana |> element("#confirmar-pular") |> render_click()

      [%{id: id}] = Sessoes.listar_sessoes(ctx.bia)

      for view <- [view_ana, view_bia] do
        assert {caminho, flash} = assert_redirect(view)
        assert caminho == ~p"/historico/#{id}"
        assert flash["info"] =~ "Sessão concluída!"
      end

      assert %{motivo: "concluida", fases_puladas: 1} = Sessoes.buscar_sessao!(ctx.bia, id)
    end

    test "quem chega no meio da sessão também vai para o resumo e para o histórico", ctx do
      {view_ana, _view_bia} = comecar_sessao(ctx)
      caio = usuario_fixture(nome: "Caio Reis")
      view_caio = abrir_aba(caio, ctx.sala)

      view_ana |> element("#confirmar-encerrar") |> render_click()

      assert {"/historico/" <> _id, _flash} = assert_redirect(view_caio)
      assert [sessao] = Sessoes.listar_sessoes(caio)
      assert length(Sessoes.buscar_sessao!(caio, sessao.id).participantes) == 3
    end

    test "só o anfitrião tem o botão de encerrar, e o processo confere", ctx do
      {view_ana, view_bia} = comecar_sessao(ctx)

      assert has_element?(view_ana, "#botao-encerrar")
      assert has_element?(view_ana, "#modal-encerrar")
      refute has_element?(view_bia, "#botao-encerrar")
      refute has_element?(view_bia, "#modal-encerrar")

      # O evento mandado sem o botão, como se alguém o forçasse
      assert render_click(view_bia, "encerrar", %{}) =~
               "Só o anfitrião pode começar ou encerrar a sessão."

      assert %SalaAoVivo{fase: :foco} = SalaAoVivo.estado(ctx.sala.codigo)
      assert Sessoes.listar_sessoes(ctx.ana) == []
    end
  end

  describe "convivência com os scripts" do
    # Sem phx-update="ignore", cada atualização da LiveView desfaria o que um script
    # mudou: a contagem (hook .Contagem), a atividade e as janelas abertas (sala.js e
    # comum.js).
    test "as partes que os scripts mudam são ignoradas nas atualizações", ctx do
      view = abrir_aba(ctx.ana, ctx.sala)

      for id <- ~w(sidebar modal-ajuda relogio anel lista-atividades
                   modal-pular modal-encerrar modal-sair) do
        assert has_element?(view, ~s(##{id}[phx-update="ignore"])), "##{id} sem phx-update"
      end
    end

    # Metas, "Estou pronto", o começo da sessão e o painel do relógio vêm do servidor:
    # se fossem ignorados, não mudariam quando alguém clica em outra aba
    test "as partes que o servidor desenha não são ignoradas", ctx do
      view = abrir_aba(ctx.ana, ctx.sala)

      for id <- ~w(tela-lobby inicio-sessao painel-metas-lobby tela-ao-vivo
                   painel-metas-ao-vivo metas-grupo painel-relogio contagem controles) do
        refute has_element?(view, ~s(##{id}[phx-update="ignore"])), "##{id} com phx-update"
      end
    end
  end
end
