defmodule NexoFocoWeb.DashboardControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures
  import NexoFoco.SessoesFixtures

  # Toda página precisa de um @usuario_atual: aqui é a Ana, posta na sessão do navegador
  setup %{conn: conn} do
    ana = usuario_fixture(nome: "Ana Souza")
    %{conn: init_test_session(conn, usuario_autenticado_id: ana.id), ana: ana}
  end

  describe "GET /dashboard" do
    test "mostra a visão geral com Visão geral ativo no menu", %{conn: conn} do
      html = conn |> get(~p"/dashboard") |> html_response(200)

      assert html =~ "NexoFoco · Visão geral"
      assert html =~ ~s(id="sidebar")
      assert html =~ ~s(class="nav-item active" href="/dashboard")
    end

    test "cumprimenta a pessoa pelo primeiro nome", %{conn: conn} do
      pagina = conn |> get(~p"/dashboard") |> html_response(200) |> LazyHTML.from_document()

      assert pagina |> LazyHTML.query(".page-heading h1") |> LazyHTML.text() == "Olá, Ana."
    end

    test "mostra as três salas mais recentes da pessoa", %{conn: conn, ana: ana} do
      [mais_antiga | recentes] =
        for numero <- 1..4, do: sala_fixture(nome: "Sala #{numero}", anfitriao: ana)

      pagina = conn |> get(~p"/dashboard") |> html_response(200) |> LazyHTML.from_document()
      cartoes = LazyHTML.query(pagina, "#salas-recentes .room-card")
      links = cartoes |> LazyHTML.query("a.room-arrow") |> LazyHTML.attribute("href")

      assert Enum.sort(links) == Enum.sort(for sala <- recentes, do: "/salas/#{sala.codigo}")
      refute "/salas/#{mais_antiga.codigo}" in links
    end

    test "sem salas, avisa que elas aparecem ali", %{conn: conn} do
      html = conn |> get(~p"/dashboard") |> html_response(200)

      assert html =~ "As salas que você criar ou em que estudar aparecem aqui."
    end

    test "o formulário Entrar com código envia POST /entrar", %{conn: conn} do
      html = conn |> get(~p"/dashboard") |> html_response(200)

      assert html =~ ~r{<form[^>]*action="/entrar"[^>]*method="post"}
      assert html =~ ~s(id="form-codigo")
      assert html =~ ~s(name="_csrf_token")
      assert html =~ ~s(name="entrada[codigo]")
    end

    test "a barra lateral e o topo mostram os dados do usuário de cada sessão", ctx do
      iris = usuario_fixture(nome: "Íris Maia Santos", cor: "purple")
      outra_conn = init_test_session(build_conn(), usuario_autenticado_id: iris.id)

      for {conn, nome, iniciais, cor} <- [
            {ctx.conn, "Ana Souza", "AS", "green"},
            {outra_conn, "Íris Maia Santos", "ÍS", "purple"}
          ] do
        pagina = conn |> get(~p"/dashboard") |> html_response(200) |> LazyHTML.from_document()

        assert pagina |> LazyHTML.query(".sidebar-profile strong") |> LazyHTML.text() == nome
        assert pagina |> LazyHTML.query(".topbar .profile-name") |> LazyHTML.text() == nome

        for seletor <- [".sidebar-profile .avatar", ".topbar .avatar"] do
          avatar = LazyHTML.query(pagina, seletor <> "." <> cor)
          assert avatar |> LazyHTML.text() |> String.trim() == iniciais
        end
      end
    end

    test "mostra as três sessões mais recentes, com link para o resumo", %{conn: conn, ana: ana} do
      sala = sala_fixture()

      [mais_antiga | recentes] =
        for dia <- 1..4 do
          inicio = DateTime.new!(Date.new!(2026, 11, dia), ~T[18:00:00], "Etc/UTC")

          sessao_fixture(sala,
            participantes: [ana.id],
            iniciada_em: inicio,
            encerrada_em: DateTime.add(inicio, 1, :hour)
          )
        end

      html = conn |> get(~p"/dashboard") |> html_response(200)

      for sessao <- recentes do
        assert html =~ ~s(href="/historico/#{sessao.id}")
      end

      refute html =~ ~s(href="/historico/#{mais_antiga.id}")
    end

    test "sem sessões, avisa que elas aparecem ali", %{conn: conn} do
      html = conn |> get(~p"/dashboard") |> html_response(200)

      assert html =~ "Suas sessões de estudo aparecem aqui quando terminarem."
    end
  end
end
