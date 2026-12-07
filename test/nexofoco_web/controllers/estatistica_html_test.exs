defmodule NexoFocoWeb.EstatisticaHTMLTest do
  use ExUnit.Case, async: true

  alias NexoFocoWeb.EstatisticaHTML

  # Os templates são funções do módulo HTML: chamamos direto e convertemos o resultado
  # em HTML, como no IEx (Unidade 4.2, "Inspecionando a Renderização de Templates").
  defp em_html(renderizado) do
    renderizado
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
    |> LazyHTML.from_fragment()
  end

  defp texto(html, seletor),
    do: html |> LazyHTML.query(seletor) |> LazyHTML.text() |> String.trim()

  # Os 7 dias de Sessoes.foco_por_dia/1, de 6 dias atrás até hoje, com o foco de cada um
  defp semana(focos) do
    hoje = Date.utc_today()
    Enum.zip(Date.range(Date.add(hoje, -6), hoje), focos)
  end

  describe "textos" do
    test "tempo de foco" do
      assert EstatisticaHTML.tempo(0) == "0 min"
      assert EstatisticaHTML.tempo(2700) == "45 min"
      assert EstatisticaHTML.tempo(5400) == "1h 30min"
      assert EstatisticaHTML.tempo(61_200) == "17h 00min"
    end

    test "sessões no singular e no plural" do
      assert EstatisticaHTML.sessoes(1) == "1 sessão"
      assert EstatisticaHTML.sessoes(3) == "3 sessões"
    end

    test "dia da semana abreviado" do
      assert EstatisticaHTML.dia_da_semana(~D[2026-11-30]) == "seg"
      assert EstatisticaHTML.dia_da_semana(~D[2026-12-05]) == "sáb"
      assert EstatisticaHTML.dia_da_semana(~D[2026-12-06]) == "dom"
    end

    test "cores das linhas por posição, repetindo depois da terceira" do
      assert Enum.map(0..3, &EstatisticaHTML.cor/1) == ["green", "purple", "peach", "green"]
    end
  end

  describe "contas" do
    test "foco na semana é a soma dos dias" do
      assert EstatisticaHTML.foco_na_semana(semana([0, 5400, 0, 0, 3000, 0, 1500])) == 9900
    end

    test "taxa de conclusão das metas, sem taxa quando não há metas" do
      assert EstatisticaHTML.taxa_de_conclusao(%{concluidas: 10, total: 12}) == 83
      assert EstatisticaHTML.taxa_de_conclusao(%{concluidas: 3, total: 3}) == 100
      assert EstatisticaHTML.taxa_de_conclusao(%{concluidas: 0, total: 0}) == nil
    end

    test "porcentagem arredondada, e 0 quando o total é 0" do
      assert EstatisticaHTML.porcentagem(1, 3) == 33
      assert EstatisticaHTML.porcentagem(7, 17) == 41
      assert EstatisticaHTML.porcentagem(0, 0) == 0
    end

    test "altura da barra: o maior dia vai a 100, um dia sem foco fica com 3" do
      dias = semana([5400, 9000, 0, 60, 0, 0, 0])

      assert EstatisticaHTML.altura(9000, dias) == 100
      assert EstatisticaHTML.altura(5400, dias) == 60
      assert EstatisticaHTML.altura(0, dias) == 3
      # Um minuto ainda aparece no gráfico
      assert EstatisticaHTML.altura(60, dias) == 3
    end
  end

  describe "componente cartoes/1" do
    test "mostra o foco da semana, as sessões, as metas e a taxa" do
      html =
        EstatisticaHTML.cartoes(%{
          totais: %{sessoes: 6, foco_segundos: 35_100},
          metas: %{concluidas: 10, total: 12},
          dias: semana([0, 0, 3000, 0, 2700, 9000, 6000])
        })
        |> em_html()

      assert texto(html, "#foco-na-semana") == "5h 45min"
      assert texto(html, "#total-de-sessoes") == "6"
      assert texto(html, "#metas-concluidas") == "10 / 12"
      assert texto(html, "#taxa-de-conclusao") == "83%"
    end

    test "sem sessões nem metas, zeros e um traço na taxa" do
      html =
        EstatisticaHTML.cartoes(%{
          totais: %{sessoes: 0, foco_segundos: 0},
          metas: %{concluidas: 0, total: 0},
          dias: semana([0, 0, 0, 0, 0, 0, 0])
        })
        |> em_html()

      assert texto(html, "#foco-na-semana") == "0 min"
      assert texto(html, "#total-de-sessoes") == "0"
      assert texto(html, "#metas-concluidas") == "0 / 0"
      assert texto(html, "#taxa-de-conclusao") == "—"
    end
  end

  describe "componente semana/1" do
    test "uma coluna por dia, com hoje por último e destacado" do
      html = EstatisticaHTML.semana(%{dias: semana([0, 5400, 0, 0, 0, 0, 9000])}) |> em_html()
      colunas = LazyHTML.query(html, "#grafico-semana .chart-column")

      assert Enum.count(colunas) == 7
      assert html |> LazyHTML.query("#grafico-semana .chart-column.today") |> Enum.count() == 1

      hoje = LazyHTML.query(html, "#grafico-semana .chart-column:last-child")
      assert hoje |> LazyHTML.attribute("class") == ["chart-column today"]
      assert texto(hoje, ".chart-amount") == "2h 30min"

      assert hoje |> LazyHTML.query(".chart-bar") |> LazyHTML.attribute("style") == [
               "height: 100%"
             ]

      alturas = colunas |> LazyHTML.query(".chart-bar") |> LazyHTML.attribute("style")
      assert alturas == Enum.map([3, 60, 3, 3, 3, 3, 100], fn altura -> "height: #{altura}%" end)

      valores = for coluna <- colunas, do: texto(coluna, ".chart-amount")
      assert valores == ["—", "1h 30min", "—", "—", "—", "—", "2h 30min"]
    end
  end
end
