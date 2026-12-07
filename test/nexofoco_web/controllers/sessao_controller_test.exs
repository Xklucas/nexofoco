defmodule NexoFocoWeb.SessaoControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures
  import NexoFoco.SessoesFixtures

  # Toda página precisa de um @usuario_atual: aqui é a Ana, posta na sessão do navegador
  setup %{conn: conn} do
    ana = usuario_fixture(nome: "Ana Souza")
    %{conn: init_test_session(conn, usuario_autenticado_id: ana.id), ana: ana}
  end

  describe "GET /historico" do
    test "mostra Histórico ativo no menu", %{conn: conn} do
      html = conn |> get(~p"/historico") |> html_response(200)

      assert html =~ "NexoFoco · Histórico"
      assert html =~ ~s(class="nav-item active" href="/historico")
    end

    test "lista só as sessões da pessoa, com link para o resumo", %{conn: conn, ana: ana} do
      sessao = sessao_fixture(sala_fixture(nome: "Estruturas de Dados"), participantes: [ana.id])

      _de_outra =
        sessao_fixture(sala_fixture(nome: "Sala de outra pessoa"),
          participantes: [usuario_fixture().id]
        )

      html = conn |> get(~p"/historico") |> html_response(200)

      assert html =~ ~s(href="/historico/#{sessao.id}")
      assert html =~ "Estruturas de Dados"
      refute html =~ "Sala de outra pessoa"
      assert html =~ "1 sessão"
    end

    test "sem sessões, mostra o estado vazio", %{conn: conn} do
      html = conn |> get(~p"/historico") |> html_response(200)

      assert html =~ ~s(class="empty-state" id="historico-vazio")
      assert html =~ "0 sessões"
    end
  end

  describe "GET /historico/:id" do
    setup %{ana: ana} do
      bia = usuario_fixture(nome: "Bia Lima")

      sessao =
        sessao_fixture(sala_fixture(nome: "Revisão de Cálculo II", ciclos: 4),
          ciclos_concluidos: 3,
          foco_segundos: 4500,
          participantes: [ana.id, bia.id],
          metas: [
            %{usuario_id: ana.id, titulo: "Resolver a lista", concluida: true},
            %{usuario_id: bia.id, titulo: "Ler o capítulo 3", concluida: false}
          ]
        )

      %{bia: bia, sessao: sessao}
    end

    test "quem não participou da sessão recebe 404, mesmo sabendo o id", %{sessao: sessao} do
      caio = usuario_fixture(nome: "Caio Reis")
      conn = init_test_session(build_conn(), usuario_autenticado_id: caio.id)

      assert_error_sent 404, fn -> get(conn, ~p"/historico/#{sessao.id}") end
    end

    test "mostra o resumo com Histórico ativo no menu", %{conn: conn, sessao: sessao} do
      html = conn |> get(~p"/historico/#{sessao.id}") |> html_response(200)

      assert html =~ "NexoFoco · Resumo da sessão"
      assert html =~ ~s(class="nav-item active" href="/historico")
      assert html =~ "Revisão de Cálculo II"
      assert html =~ "Sessão concluída"
    end

    test "mostra duração, foco e ciclos", %{conn: conn, sessao: sessao} do
      html = conn |> get(~p"/historico/#{sessao.id}") |> html_response(200)

      # A fixture dura 1h55; o foco foi de 4500 s
      assert html =~ ~s(<strong id="resumo-duracao">1h 55min</strong>)
      assert html =~ ~r{id="resumo-foco">\s*1h 15min\s*</strong>}
      assert html =~ ~s(<span id="resumo-ciclos">3</span>)
      assert html =~ ~s(<small id="resumo-planejados">/ 4</small>)
    end

    test "mostra cada participante com as metas feitas e pendentes", ctx do
      html = ctx.conn |> get(~p"/historico/#{ctx.sessao.id}") |> html_response(200)

      assert html =~ ~s(id="participante-#{ctx.ana.id}")
      assert html =~ ~s(id="participante-#{ctx.bia.id}")
      assert html =~ "Ana Souza (você)"
      assert html =~ "Resolver a lista"
      assert html =~ "Ler o capítulo 3"
      # Uma meta de duas feita no grupo
      assert html =~ ~s(<span id="resumo-metas">1</span>)
      assert html =~ ~s(<small id="resumo-metas-total">/ 2</small>)
    end

    test "responde 404 para sessão que não existe", %{conn: conn} do
      assert_error_sent 404, fn -> get(conn, ~p"/historico/-1") end
    end
  end
end
