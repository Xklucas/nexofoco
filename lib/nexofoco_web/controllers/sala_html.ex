defmodule NexoFocoWeb.SalaHTML do
  @moduledoc """
  Templates do `NexoFocoWeb.SalaController`, um arquivo por ação em `sala_html/`,
  e as funções auxiliares que eles usam.

  `sala.html.heex` é um componente reaproveitado: o cartão de uma sala, usado em
  Minhas salas e na visão geral:

      <SalaHTML.sala sala={sala} situacao={SalaHTML.situacao(sala)} />
  """
  use NexoFocoWeb, :html

  alias NexoFoco.SalaAoVivo
  alias NexoFoco.Salas.Sala
  alias NexoFocoWeb.Presence

  embed_templates "sala_html/*"

  @doc "Os temas do select de \"Criar sala\", os mesmos que o changeset aceita."
  def temas, do: Sala.temas()

  @doc """
  As mensagens de erro de um ou mais campos do formulário, traduzidas por
  `translate_error/1` e juntas num texto só: `erros(f[:nome])` → `"Dê um nome para a sala."`.

  Fica vazio (`""`) na primeira vez que o formulário abre: o Phoenix só mostra os
  erros depois de uma tentativa de gravar (`changeset.action` preenchido).
  """
  def erros(campos) when is_list(campos) do
    campos
    |> Enum.flat_map(fn campo -> campo.errors end)
    |> Enum.map_join(" ", &translate_error/1)
  end

  def erros(campo), do: erros([campo])

  # ---- Cartão da sala ----

  @doc """
  Em que pé a sala está agora: a classe que o filtro do `salas.js` procura no cartão
  e o texto do selo.

    * "Em sessão" - o processo da sala ao vivo (`NexoFoco.SalaAoVivo`) está com a
      sessão em andamento, mesmo que ninguém esteja com a sala aberta
    * "No lobby" - o processo está no lobby e tem alguém na sala esperando
      (`NexoFocoWeb.Presence`), ou a sala nunca teve sessão
    * "Concluída" - a sala já tem sessão gravada e ninguém está no lobby

  O processo para no fim de cada sessão, mas quem abre a sala depois (pelo cartão
  ou pelo "Voltar" do navegador, saindo do resumo) abre o lobby de novo, e ele fica
  aberto depois que a pessoa sai. Por isso o lobby só conta com alguém nele: um
  lobby vazio não esconde que a sala já teve sessão.

  As sessões vêm carregadas de `NexoFoco.Salas.listar_salas/1`.
  """
  def situacao(%Sala{codigo: codigo, sessoes: sessoes}) do
    estado = SalaAoVivo.estado(codigo)

    cond do
      estado && SalaAoVivo.em_andamento?(estado) ->
        %{classe: "sala-ao-vivo", texto: "Em sessão"}

      estado && map_size(Presence.presentes(codigo)) > 0 ->
        %{classe: "sala-lobby", texto: "No lobby"}

      match?([_ | _], sessoes) ->
        %{classe: "sala-concluida", texto: "Concluída"}

      true ->
        %{classe: "sala-lobby", texto: "No lobby"}
    end
  end

  @doc """
  Quem estuda na sala: o anfitrião primeiro e depois quem já fez alguma sessão nela,
  em ordem alfabética e sem repetir. A sala precisa vir com `:anfitriao` e
  `sessoes: :participantes` carregados, como em `NexoFoco.Salas.listar_salas/1`.
  """
  def pessoas(%Sala{} = sala) do
    participantes =
      sala.sessoes
      |> Enum.flat_map(fn sessao -> sessao.participantes end)
      |> Enum.sort_by(fn participante -> participante.nome end)

    Enum.uniq_by([sala.anfitriao | participantes], fn pessoa -> pessoa.id end)
  end

  @doc "O texto ao lado dos avatares: `[pessoa]` → `\"1 pessoa\"`."
  def contagem_de_pessoas([_unica]), do: "1 pessoa"
  def contagem_de_pessoas(pessoas), do: "#{length(pessoas)} pessoas"

  @doc "A cor do ícone do cartão, conforme o tema da sala."
  def cor_do_tema("Computação"), do: "purple"
  def cor_do_tema("Leitura"), do: "peach"
  def cor_do_tema("Idiomas"), do: "blue"
  def cor_do_tema(_tema), do: "green"

  @doc "`1` → `\"1 ciclo\"`, `4` → `\"4 ciclos\"`, como no histórico."
  defdelegate ciclos(quantidade), to: NexoFocoWeb.SessaoHTML
end
