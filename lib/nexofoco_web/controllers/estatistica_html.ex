defmodule NexoFocoWeb.EstatisticaHTML do
  @moduledoc """
  Templates do `NexoFocoWeb.EstatisticaController`, um arquivo por ação em `estatistica_html/`,
  e as funções auxiliares que eles usam.

  Dois templates são componentes reaproveitados no dashboard:

    * `cartoes.html.heex` - os quatro cartões (foco na semana, sessões, metas
      concluídas e taxa de conclusão):
      `<EstatisticaHTML.cartoes totais={@totais} metas={@metas} dias={@foco_por_dia} />`
    * `semana.html.heex` - o gráfico dos últimos 7 dias:
      `<EstatisticaHTML.semana dias={@foco_por_dia} />`

  Os dados vêm das consultas de `NexoFoco.Sessoes` (`totais/1`, `contar_metas/1`,
  `foco_por_dia/1`, `foco_por_tema/1` e `foco_por_sala/1`).
  """
  use NexoFocoWeb, :html

  alias NexoFocoWeb.SessaoHTML

  embed_templates "estatistica_html/*"

  @dias_da_semana ~w(seg ter qua qui sex sáb dom)

  # As cores que o CSS tem para o ponto (.dot) de cada linha de "Foco por tema" e "por sala"
  @cores ~w(green purple peach)

  @doc """
  Um tempo de foco em texto, como no histórico: `5400` → `\"1h 30min\"`,
  `2700` → `\"45 min\"`. Sem foco nenhum, `\"0 min\"`.
  """
  def tempo(0), do: "0 min"
  def tempo(segundos), do: SessaoHTML.formatar_duracao(segundos)

  @doc "O foco da semana: a soma dos dias de `NexoFoco.Sessoes.foco_por_dia/1`."
  def foco_na_semana(dias) do
    dias
    |> Enum.map(fn {_dia, segundos} -> segundos end)
    |> Enum.sum()
  end

  @doc """
  Que parte das metas foi concluída, em porcentagem: `%{concluidas: 10, total: 12}` → `83`.
  Sem nenhuma meta, `nil`: a página mostra um traço.
  """
  def taxa_de_conclusao(%{total: 0}), do: nil

  def taxa_de_conclusao(%{concluidas: concluidas, total: total}),
    do: porcentagem(concluidas, total)

  @doc """
  `parte` em porcentagem de `total`, arredondada: `porcentagem(1, 3)` → `33`.
  Com total 0 (sessões encerradas antes do primeiro foco), dá 0.
  """
  def porcentagem(_parte, 0), do: 0
  def porcentagem(parte, total), do: round(parte * 100 / total)

  @doc "`1` → `\"1 sessão\"`, `3` → `\"3 sessões\"`."
  def sessoes(1), do: "1 sessão"
  def sessoes(quantidade), do: "#{quantidade} sessões"

  @doc "A cor do ponto da linha na `posicao` (0, 1, 2...): verde, roxo, pêssego e repete."
  def cor(posicao), do: Enum.at(@cores, rem(posicao, length(@cores)))

  # ---- Gráfico da semana ----

  @doc "O dia da semana abreviado: `~D[2026-12-06]` (um domingo) → `\"dom\"`."
  def dia_da_semana(data), do: Enum.at(@dias_da_semana, Date.day_of_week(data) - 1)

  @doc "Se `data` é hoje (em UTC), para destacar a última coluna do gráfico."
  def hoje?(data), do: data == Date.utc_today()

  @doc "O texto acima da barra: o tempo de foco do dia, ou um traço se não houve foco."
  def foco_no_dia(0), do: "—"
  def foco_no_dia(segundos), do: tempo(segundos)

  @doc """
  A altura da barra de um dia, em porcentagem: o dia com mais foco na semana vai
  até o topo (100) e os outros são proporcionais a ele. Um dia sem foco fica com 3,
  só um risco no fundo do gráfico.
  """
  def altura(0, _dias), do: 3

  def altura(segundos, dias) do
    maior = dias |> Enum.map(fn {_dia, foco} -> foco end) |> Enum.max()
    max(porcentagem(segundos, maior), 3)
  end
end
