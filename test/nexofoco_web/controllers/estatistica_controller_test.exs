defmodule NexoFocoWeb.EstatisticaControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures
  import NexoFoco.SessoesFixtures

  # As estatísticas são de quem está usando o site: aqui é a Ana, posta na sessão do navegador
  setup %{conn: conn} do
    ana = usuario_fixture(nome: "Ana Souza")
    %{conn: init_test_session(conn, usuario_autenticado_id: ana.id), ana: ana}
  end

  defp pagina(conn),
    do: conn |> get(~p"/estatisticas") |> html_response(200) |> LazyHTML.from_document()

  defp texto(pagina, seletor),
    do: pagina |> LazyHTML.query(seletor) |> LazyHTML.text() |> String.trim()

  # Uma sessão de `minutos` minutos de foco da Ana, com as `metas`, que começou há `dias` dias
  defp sessao_da_ana(sala, ana, dias, minutos, metas) do
    inicio = DateTime.new!(Date.add(Date.utc_today(), -dias), ~T[00:00:00], "Etc/UTC")

    sessao_fixture(sala,
      participantes: [ana.id],
      iniciada_em: inicio,
      encerrada_em: DateTime.add(inicio, minutos, :minute),
      foco_segundos: minutos * 60,
      metas: metas
    )
  end

  describe "GET /estatisticas" do
    test "mostra Estatísticas ativo no menu e sem script próprio", %{conn: conn} do
      html = conn |> get(~p"/estatisticas") |> html_response(200)

      assert html =~ ~s(class="nav-item active" href="/estatisticas")
      assert html =~ ~s(src="/js/comum.js")
      refute html =~ ~r{src="/js/(?!comum)[a-z]+\.js"}
    end

    test "mostra os números das sessões da pessoa", %{conn: conn, ana: ana} do
      estruturas = sala_fixture(nome: "Estruturas de Dados", tema: "Computação")
      calculo = sala_fixture(nome: "Revisão de Cálculo II", tema: "Matemática")
      meta = fn titulo, feita? -> %{usuario_id: ana.id, titulo: titulo, concluida: feita?} end

      sessao_da_ana(estruturas, ana, 1, 150, [meta.("Revisar árvores", true)])
      sessao_da_ana(estruturas, ana, 9, 150, [meta.("Resolver exercícios", false)])
      sessao_da_ana(calculo, ana, 2, 100, [meta.("Resolver a lista", true)])
      # A sessão de outra pessoa não conta
      sessao_fixture(calculo, participantes: [usuario_fixture().id], foco_segundos: 9000)

      pagina = pagina(conn)

      assert texto(pagina, "#tempo-total") == "6h 40min"
      assert texto(pagina, "#foco-na-semana") == "4h 10min"
      assert texto(pagina, "#total-de-sessoes") == "3"
      assert texto(pagina, "#metas-concluidas") == "2 / 3"
      assert texto(pagina, "#taxa-de-conclusao") == "67%"
      assert pagina |> LazyHTML.query("#grafico-semana .chart-column") |> Enum.count() == 7

      temas = LazyHTML.query(pagina, "#foco-por-tema .subject-stat")

      assert temas |> LazyHTML.query("span") |> Enum.map(&LazyHTML.text/1) == [
               "Computação",
               "Matemática"
             ]

      assert temas |> LazyHTML.query("strong") |> Enum.map(&LazyHTML.text/1) == [
               "5h 00min",
               "1h 40min"
             ]

      salas = LazyHTML.query(pagina, "#foco-por-sala .subject-stat")

      assert salas |> LazyHTML.query("span") |> Enum.map(&LazyHTML.text/1) ==
               ["Estruturas de Dados", "Revisão de Cálculo II"]

      assert salas |> LazyHTML.query("strong") |> Enum.map(&LazyHTML.text/1) ==
               ["5h 00min · 2 sessões", "1h 40min · 1 sessão"]

      # A barra de cada sala é a parte dela no tempo total: 300 e 100 de 400 minutos
      larguras = salas |> LazyHTML.query(".progress-track > div") |> LazyHTML.attribute("style")
      assert larguras == ["width: 75%", "width: 25%"]
    end

    test "sem sessões, zeros e os avisos de que os números aparecem ali", %{conn: conn} do
      pagina = pagina(conn)

      assert texto(pagina, "#tempo-total") == "0 min"
      assert texto(pagina, "#total-de-sessoes") == "0"
      assert texto(pagina, "#taxa-de-conclusao") == "—"
      assert pagina |> LazyHTML.query("#foco-por-tema .subject-stat") |> Enum.count() == 0
      assert pagina |> LazyHTML.query("#foco-por-tema p.muted") |> Enum.count() == 1
      assert pagina |> LazyHTML.query("#foco-por-sala .subject-stat") |> Enum.count() == 0
      assert pagina |> LazyHTML.query("#foco-por-sala p.muted") |> Enum.count() == 1
    end
  end
end
