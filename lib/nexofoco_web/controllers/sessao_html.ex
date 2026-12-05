defmodule NexoFocoWeb.SessaoHTML do
  @moduledoc """
  Templates do `NexoFocoWeb.SessaoController`, um arquivo por ação em `sessao_html/`,
  e as funções auxiliares que eles usam para mostrar uma sessão.

  Dois templates são componentes reaproveitados:

    * `sessao.html.heex` - a linha de uma sessão, usada no histórico e nas sessões
      recentes do dashboard: `<SessaoHTML.sessao sessao={sessao} usuario={@usuario_atual} />`
    * `meta.html.heex` - uma meta no resumo, com check se foi feita: `<.meta meta={meta} />`

  Os horários aparecem como estão no banco, em UTC.
  """
  use NexoFocoWeb, :html

  embed_templates "sessao_html/*"

  @meses ~w(janeiro fevereiro março abril maio junho julho agosto setembro outubro novembro dezembro)

  # ---- Datas ----

  @doc "Dia do mês com dois dígitos: `~U[2026-10-05 15:30:00Z]` → `\"05\"`."
  def dia(data), do: dois_digitos(data.day)

  @doc "Mês abreviado: `~U[2026-10-05 15:30:00Z]` → `\"out\"`."
  def mes_abreviado(data), do: data.month |> nome_do_mes() |> String.slice(0, 3)

  @doc "Data e hora por extenso: `~U[2026-10-10 15:30:00Z]` → `\"10 de outubro às 15:30\"`."
  def data_por_extenso(data) do
    "#{data.day} de #{nome_do_mes(data.month)} às #{dois_digitos(data.hour)}:#{dois_digitos(data.minute)}"
  end

  @doc """
  Classes que o filtro de período do `historico.js` procura em cada linha:
  `ultimos-7` e `ultimos-30`.
  """
  def classes_de_periodo(data) do
    dias = DateTime.diff(DateTime.utc_now(), data, :day)

    cond do
      dias < 7 -> "ultimos-30 ultimos-7"
      dias < 30 -> "ultimos-30"
      true -> ""
    end
  end

  defp nome_do_mes(mes), do: Enum.at(@meses, mes - 1)

  defp dois_digitos(numero), do: numero |> Integer.to_string() |> String.pad_leading(2, "0")

  # ---- Durações e contagens ----

  @doc """
  Segundos em texto, como o `formatarDuracao` do `comum.js`:
  `40` → `\"40 s\"`, `1500` → `\"25 min\"`, `6000` → `\"1h 40min\"`.
  """
  def formatar_duracao(segundos) when segundos < 60, do: "#{segundos} s"
  def formatar_duracao(segundos) when segundos < 3600, do: "#{div(segundos, 60)} min"

  def formatar_duracao(segundos) do
    minutos = div(segundos, 60)
    "#{div(minutos, 60)}h #{dois_digitos(rem(minutos, 60))}min"
  end

  @doc "Quanto tempo a sessão durou, do início ao fim, em segundos."
  def duracao(sessao), do: DateTime.diff(sessao.encerrada_em, sessao.iniciada_em)

  def ciclos(1), do: "1 ciclo"
  def ciclos(quantidade), do: "#{quantidade} ciclos"

  @doc "O contador do histórico: `[sessao]` → `\"1 sessão\"`, `[]` → `\"0 sessões\"`."
  def contagem_de_sessoes([_unica]), do: "1 sessão"
  def contagem_de_sessoes(sessoes), do: "#{length(sessoes)} sessões"

  @doc "O texto do selo do resumo, conforme o `motivo` da sessão."
  def motivo("concluida"), do: "Sessão concluída"
  def motivo("encerrada"), do: "Sessão encerrada pelo anfitrião"

  # ---- Metas e participantes ----

  @doc "As metas de uma pessoa, entre as metas da sessão."
  def metas_de(metas, usuario) do
    Enum.filter(metas, fn meta -> meta.usuario_id == usuario.id end)
  end

  @doc "Quantas metas da lista foram concluídas."
  def concluidas(metas), do: Enum.count(metas, fn meta -> meta.concluida end)

  @doc "Feitas / total: `\"1/2\"`."
  def contagem_de_metas(metas), do: "#{concluidas(metas)}/#{length(metas)}"

  @doc """
  Cada participante da sessão, em ordem alfabética, com as próprias metas:
  `[{%Usuario{}, [%Meta{}, ...]}, ...]`.
  """
  def metas_por_participante(sessao) do
    sessao.participantes
    |> Enum.sort_by(fn participante -> participante.nome end)
    |> Enum.map(fn participante -> {participante, metas_de(sessao.metas, participante)} end)
  end

  @doc "Iniciais para o avatar: `\"Lucas Góes\"` → `\"LG\"`, `\"Ana\"` → `\"A\"`."
  def iniciais(nome) do
    nome
    |> String.split()
    |> primeira_e_ultima()
    |> String.upcase()
  end

  defp primeira_e_ultima([unica]), do: String.first(unica)

  defp primeira_e_ultima([primeira | resto]),
    do: String.first(primeira) <> String.first(List.last(resto))
end
