defmodule NexoFocoWeb.SalaLiveTest do
  use NexoFocoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures

  alias NexoFocoWeb.Presence
  alias Phoenix.Socket.Broadcast

  # Cada teste usa uma sala com código sorteado. A saída da presença é assíncrona,
  # então uma sala com código fixo poderia ainda ter alguém do teste anterior.
  setup do
    ana = usuario_fixture(nome: "Ana Souza", cor: "peach")
    bia = usuario_fixture(nome: "Bia Lima", cor: "purple")
    sala = sala_fixture(nome: "Estruturas de Dados", foco_min: 50, anfitriao: ana)

    %{ana: ana, bia: bia, sala: sala}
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
      assert has_element?(view, ~s(#dados-sala[data-codigo="#{ctx.sala.codigo}"][data-foco="50"]))
      assert has_element?(view, "#tela-lobby")
      assert has_element?(view, "#modal-encerrar")
    end

    test "aceita o código em minúsculas", ctx do
      {:ok, view, _html} =
        build_conn()
        |> init_test_session(usuario_autenticado_id: ctx.ana.id)
        |> live(~p"/salas/#{String.downcase(ctx.sala.codigo)}")

      assert has_element?(view, ~s(#dados-sala[data-codigo="#{ctx.sala.codigo}"]))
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
      assert has_element?(view_ana, ~s(#meu-papel[data-papel="Anfitrião"]))

      assert has_element?(view_bia, "#presente-lobby-#{ctx.bia.id}", "(você)")
      assert has_element?(view_bia, "#presente-lobby-#{ctx.bia.id}", "Participante")
      assert has_element?(view_bia, ~s(#meu-papel[data-papel="Participante"]))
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

      # O sala.js roda nessa primeira carga e procura estes elementos
      refute Enum.empty?(LazyHTML.query(html, "#presente-lobby-#{ctx.bia.id} #meu-status"))
      refute Enum.empty?(LazyHTML.query(html, "#presente-ao-vivo-#{ctx.bia.id} #meu-papel"))
    end
  end

  describe "convivência com o sala.js" do
    # Sem phx-update="ignore", cada entrada ou saída desfaria o que o script mudou:
    # as metas criadas, o relógio, as janelas abertas. Saem desta lista com a C3 e a C4.
    test "as partes que o sala.js e o comum.js mudam são ignoradas nas atualizações", ctx do
      view = abrir_aba(ctx.ana, ctx.sala)

      for id <- ~w(sidebar modal-ajuda inicio-sessao painel-metas-lobby meu-status
                   painel-relogio painel-metas-ao-vivo meu-papel metas-grupo
                   lista-atividades modal-pular modal-encerrar modal-sair) do
        assert has_element?(view, ~s(##{id}[phx-update="ignore"])), "##{id} sem phx-update"
      end
    end

    # Trocar as classes pelo sala.js seria desfeito na próxima atualização da lista
    test "\"Começar a sessão\" troca as telas por comandos JS da LiveView", ctx do
      view = abrir_aba(ctx.ana, ctx.sala)

      assert has_element?(view, ~s(#botao-comecar[phx-click*="#tela-ao-vivo"]))
    end
  end
end
