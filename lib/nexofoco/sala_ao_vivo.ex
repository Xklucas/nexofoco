defmodule NexoFoco.SalaAoVivo do
  @moduledoc """
  O processo de uma sala ao vivo: a fonte de verdade do relógio da sessão.

  Cada sala aberta roda num `GenServer` próprio, iniciado pelo `DynamicSupervisor`
  `NexoFoco.SalaAoVivo.Supervisor` e achado pelo código no `Registry`
  `NexoFoco.SalaAoVivo.Registry`. Se uma sala cai, as outras continuam, e ela não é
  reiniciada: o próximo `abrir/1` começa uma sala nova, no lobby.

  O estado (`%SalaAoVivo{}`) guarda a fase, o ciclo, os horários de início e fim da
  fase, quem está pronto e as metas, além dos números que vão para o resumo.

  ## Lobby

  Antes de começar, cada pessoa escreve as metas dela e marca "Estou pronto"
  (`marcar_pronto/3`). Só o anfitrião começa a sessão, e só quando todos que estão
  na sala marcaram que estão prontos (`comecar/3`). Quem está na sala vem do
  `NexoFocoWeb.Presence`, que este processo não conhece: quem chama `comecar/3`
  manda a lista.

  As metas são de quem as escreveu: só a dona marca (`marcar_meta/4`) e remove
  (`remover_meta/3`) as dela. Dá para adicionar e marcar metas também com a sessão
  em andamento, mas remover só no lobby.

  ## Fases

      :lobby → :foco → :intervalo → :foco → ... → foco do último ciclo → :concluida

  O foco do último ciclo não tem intervalo depois: quando acaba, a sessão fica
  `:concluida`. Com a sessão em andamento (`:foco` ou `:intervalo`), `encerrar/2`
  leva a `:encerrada`. A pausa não é uma fase: o relógio para e `pausada_em` diz
  desde quando.

  A fase troca sozinha no horário de `fase_fim`, com `Process.send_after/3`.

  ## Fim da sessão

  Quando a sessão termina, concluída ou encerrada pelo anfitrião (`encerrar/2`), o
  processo grava o resultado com `NexoFoco.Sessoes.registrar_sessao/2`, avisa todo
  mundo com o id da sessão gravada (`sessao_id`) e para. Quem gravar é o processo,
  e não as abas, porque só ele sabe quando a sessão acaba: o tempo do último foco
  pode acabar sem ninguém clicar em nada, ou com todos de abas fechadas. Depois de
  parar, a sala abre de novo no lobby, pronta para outra sessão.

  Entram no histórico os participantes: quem estava na sala no começo (os
  `presentes` de `comecar/3`) e quem chegou depois, com a sessão em andamento
  (`participar/2`). As metas gravadas são as dessas pessoas.

  ## Avisos

  Cada mudança é avisada pelo `Phoenix.PubSub`, no tópico `topico(codigo)`, com a
  mensagem `{:sala_ao_vivo, evento, %SalaAoVivo{}}`. O `evento` diz o que causou a
  mudança, e o estado é o novo:

    * `:pronto_mudou` - alguém marcou ou desmarcou "Estou pronto"
    * `:metas_mudaram` - alguém adicionou, marcou ou removeu uma meta
    * `:comecou` - o anfitrião começou a sessão
    * `:pausou` e `:retomou` - o relógio parou ou voltou a andar
    * `:pulou` - alguém pulou a fase
    * `:fase_mudou` - o tempo da fase acabou
    * `:encerrou` - o anfitrião encerrou antes do fim

  Quem quer saber se a sessão terminou olha `fase` (`:concluida` ou `:encerrada`),
  porque pular o foco do último ciclo e o fim do tempo dele também a concluem. Esse
  é o último aviso da sala: ele já traz o `sessao_id` (ou `nil`, se não deu para
  gravar), e o processo para logo depois.
  """
  use GenServer

  require Logger

  alias NexoFoco.Salas.Sala
  alias NexoFoco.Sessoes

  @registry NexoFoco.SalaAoVivo.Registry
  @supervisor NexoFoco.SalaAoVivo.Supervisor

  @em_andamento [:foco, :intervalo]
  @terminada [:concluida, :encerrada]

  # O mesmo limite do título na tabela `metas` (NexoFoco.Sessoes.Meta)
  @titulo_max 150
  # Cada pessoa tem até este número de metas. Todo aviso leva todas as metas da
  # sala, então uma lista sem limite pesaria para todo mundo.
  @metas_max 20

  @typedoc "A fase da sessão. A pausa não é uma fase: veja `pausada?/1`."
  @type fase :: :lobby | :foco | :intervalo | :concluida | :encerrada

  @typedoc "Uma meta da sessão. Veja `metas` em `t:t/0`."
  @type meta :: %{
          id: pos_integer(),
          usuario_id: integer(),
          titulo: String.t(),
          concluida: boolean()
        }

  @typedoc """
  O estado da sala:

    * `sala` - a `%Sala{}` com o ritmo (`foco_min`, `intervalo_min`, `ciclos`)
    * `fase` e `ciclo` - onde a sessão está; `ciclo` vai de 1 a `sala.ciclos`
    * `fase_inicio` e `fase_fim` - quando a fase começou e quando vai acabar (UTC).
      Com o relógio pausado, os dois são empurrados para a frente ao retomar.
    * `pausada_em` - desde quando o relógio está parado, ou `nil` se está andando
    * `prontos` - os `usuario_id` de quem marcou "Estou pronto"
    * `metas` - as metas da sessão, na ordem em que foram escritas, no formato de
      `NexoFoco.Sessoes.registrar_sessao/2` mais um `id`:
      `%{id, usuario_id, titulo, concluida}`. O `id` vem de `proximo_id_meta` e só
      vale dentro da sala.
    * `participantes` - os `usuario_id` de quem participa da sessão, que vão para o
      histórico. Fica vazio até o começo.
    * `iniciada_em`, `encerrada_em`, `ciclos_concluidos`, `fases_puladas` e
      `foco_segundos` - os números do resumo da sessão
    * `sessao_id` - o id da sessão gravada no fim, ou `nil` antes disso (e se não deu
      para gravar)
    * `ms_por_minuto`, `alarme` e `gravar` - uso interno: quantos milissegundos dura
      um minuto da sala (60 000, menos nos testes), a referência do aviso de fim de
      fase e a função que grava o resultado (veja `start_link/1`)
  """
  @type t :: %__MODULE__{
          sala: %Sala{},
          fase: fase(),
          ciclo: pos_integer(),
          fase_inicio: DateTime.t() | nil,
          fase_fim: DateTime.t() | nil,
          pausada_em: DateTime.t() | nil,
          prontos: MapSet.t(integer()),
          metas: [meta()],
          proximo_id_meta: pos_integer(),
          participantes: MapSet.t(integer()),
          iniciada_em: DateTime.t() | nil,
          encerrada_em: DateTime.t() | nil,
          ciclos_concluidos: non_neg_integer(),
          fases_puladas: non_neg_integer(),
          foco_segundos: non_neg_integer(),
          sessao_id: pos_integer() | nil,
          ms_por_minuto: pos_integer(),
          alarme: reference() | nil,
          gravar: (%Sala{}, map() -> {:ok, %{id: pos_integer()}} | {:error, term()})
        }

  defstruct sala: nil,
            fase: :lobby,
            ciclo: 1,
            fase_inicio: nil,
            fase_fim: nil,
            pausada_em: nil,
            prontos: MapSet.new(),
            metas: [],
            proximo_id_meta: 1,
            participantes: MapSet.new(),
            iniciada_em: nil,
            encerrada_em: nil,
            ciclos_concluidos: 0,
            fases_puladas: 0,
            foco_segundos: 0,
            sessao_id: nil,
            ms_por_minuto: 60_000,
            alarme: nil,
            gravar: &Sessoes.registrar_sessao/2

  ## Abrir e achar a sala

  @doc """
  Abre a sala: inicia o processo dela no `DynamicSupervisor`, se ainda não existir.

  Devolve `{:ok, pid}`, com o mesmo `pid` para todo mundo que abrir a mesma sala,
  mesmo que duas pessoas abram ao mesmo tempo.
  """
  def abrir(%Sala{codigo: codigo} = sala) when is_binary(codigo) do
    case DynamicSupervisor.start_child(@supervisor, {__MODULE__, sala: sala}) do
      {:error, {:already_started, pid}} -> {:ok, pid}
      resultado -> resultado
    end
  end

  @doc "O `pid` da sala aberta com esse código, ou `nil`."
  def buscar(codigo), do: GenServer.whereis(via(codigo))

  @doc "O estado atual da sala (`%SalaAoVivo{}`), ou `nil` se ela não está aberta."
  def estado(codigo) do
    case chamar(codigo, :estado) do
      {:error, :sala_fechada} -> nil
      estado -> estado
    end
  end

  ## Comandos do lobby

  @doc """
  Marca (`pronto? = true`) ou desmarca "Estou pronto" para a pessoa. Só vale no lobby.

  Devolve `:ok`, `{:error, :ja_comecou}` ou `{:error, :sala_fechada}`.
  """
  def marcar_pronto(codigo, usuario_id, pronto?) when is_boolean(pronto?) do
    chamar(codigo, {:marcar_pronto, usuario_id, pronto?})
  end

  @doc """
  Adiciona uma meta da pessoa, ainda não concluída, no fim da lista. Vale no lobby e
  com a sessão em andamento.

  O título perde os espaços das pontas e precisa ter de 1 a #{@titulo_max} caracteres.
  Cada pessoa tem até #{@metas_max} metas.

  Devolve `{:ok, meta}` ou `{:error, motivo}`, com o `motivo` `:titulo_vazio`,
  `:titulo_longo`, `:metas_demais` ou `:sala_fechada`.
  """
  def adicionar_meta(codigo, usuario_id, titulo) when is_binary(titulo) do
    chamar(codigo, {:adicionar_meta, usuario_id, titulo})
  end

  @doc """
  Marca a meta como concluída (`concluida? = true`) ou não. Vale no lobby e com a
  sessão em andamento, e só para a dona da meta.

  Devolve `:ok` ou `{:error, motivo}`, com o `motivo` `:meta_nao_encontrada` (também
  quando a meta é de outra pessoa) ou `:sala_fechada`.
  """
  def marcar_meta(codigo, usuario_id, meta_id, concluida?) when is_boolean(concluida?) do
    chamar(codigo, {:marcar_meta, usuario_id, meta_id, concluida?})
  end

  @doc """
  Remove a meta. Só vale no lobby, e só para a dona da meta.

  Devolve `:ok` ou `{:error, motivo}`, com o `motivo` `:meta_nao_encontrada`,
  `:ja_comecou` ou `:sala_fechada`.
  """
  def remover_meta(codigo, usuario_id, meta_id) do
    chamar(codigo, {:remover_meta, usuario_id, meta_id})
  end

  ## Comandos da sessão

  @doc """
  Começa a sessão: sai do lobby para o foco do ciclo 1.

  Só o anfitrião da sala começa, e só quando ele e todos os `presentes` (os
  `usuario_id` de quem está na sala agora) marcaram "Estou pronto". Veja
  `todos_prontos?/2`. O anfitrião e os presentes são os primeiros participantes.

  Devolve `:ok` ou `{:error, motivo}`, com o `motivo` `:so_o_anfitriao`,
  `:faltam_prontos`, `:ja_comecou` ou `:sala_fechada`.
  """
  def comecar(codigo, usuario_id, presentes) when is_list(presentes) do
    chamar(codigo, {:comecar, usuario_id, presentes})
  end

  @doc """
  Conta a pessoa entre os participantes da sessão em andamento, para ela ir para o
  histórico mesmo tendo chegado depois do começo. A `NexoFocoWeb.SalaLive` chama ao
  conectar.

  Fora da sessão em andamento, não muda nada: no lobby, os participantes ainda vão
  ser decididos por `comecar/3`. Devolve `:ok` ou `{:error, :sala_fechada}`.
  """
  def participar(codigo, usuario_id), do: chamar(codigo, {:participar, usuario_id})

  @doc """
  Para o relógio. Pausar uma sala já pausada não muda nada e também devolve `:ok`.

  Os comandos `pausar/1`, `retomar/1`, `pular/2` e `encerrar/2` só valem com a
  sessão em andamento. Fora dela, devolvem `{:error, :nao_esta_em_andamento}`, e,
  com a sala fechada, `{:error, :sala_fechada}`.
  """
  def pausar(codigo), do: chamar(codigo, :pausar)

  @doc """
  Faz o relógio voltar a andar de onde parou. Sem pausa, não muda nada e devolve `:ok`.
  """
  def retomar(codigo), do: chamar(codigo, :retomar)

  @doc """
  Pula para a próxima fase e conta uma fase pulada. Um foco pulado não conta como
  ciclo concluído, e pular o foco do último ciclo conclui a sessão.

  Com o relógio pausado, a próxima fase começa pausada, com o tempo cheio.

  Opções:
    * `:de` - a fase que a pessoa quer pular, como `{fase, ciclo}`. Se a sala já
      estiver em outra fase, não pula e devolve `{:error, :outra_fase}`. Assim,
      duas pessoas que clicam em "Pular fase" ao mesmo tempo pulam uma fase só,
      e um clique que chega depois de o tempo acabar não pula a fase seguinte.
  """
  def pular(codigo, opcoes \\ []), do: chamar(codigo, {:pular, Keyword.get(opcoes, :de)})

  @doc """
  Encerra a sessão antes do fim: a fase vira `:encerrada`, o resultado é gravado e o
  processo para (veja "Fim da sessão" acima). Só o anfitrião encerra; para os
  outros, devolve `{:error, :so_o_anfitriao}`.
  """
  def encerrar(codigo, usuario_id), do: chamar(codigo, {:encerrar, usuario_id})

  ## Avisos e contas do relógio

  @doc "O tópico do `Phoenix.PubSub` em que a sala avisa as mudanças."
  def topico(codigo), do: "sala_ao_vivo:" <> codigo

  @doc "Inscreve o processo que chama nos avisos da sala. Veja a documentação do módulo."
  def inscrever(codigo), do: Phoenix.PubSub.subscribe(NexoFoco.PubSub, topico(codigo))

  @doc """
  Quantos milissegundos faltam para a fase acabar, no instante `agora`. Com o
  relógio pausado, o tempo restante não muda. Fora de uma fase, é 0.
  """
  def restante_ms(%__MODULE__{} = estado, agora \\ DateTime.utc_now()) do
    case estado do
      %{fase_fim: nil} ->
        0

      %{fase_fim: fim, pausada_em: pausada_em} ->
        max(DateTime.diff(fim, pausada_em || agora, :millisecond), 0)
    end
  end

  @doc "Se o relógio está parado."
  def pausada?(%__MODULE__{pausada_em: pausada_em}), do: pausada_em != nil

  @doc "Se a sessão está em andamento (no foco ou no intervalo, pausada ou não)."
  def em_andamento?(%__MODULE__{fase: fase}), do: fase in @em_andamento

  ## Contas do lobby

  @doc "Se a pessoa marcou \"Estou pronto\"."
  def pronto?(%__MODULE__{prontos: prontos}, usuario_id), do: MapSet.member?(prontos, usuario_id)

  @doc """
  Se todas essas pessoas (`usuario_id`) marcaram "Estou pronto". É a regra que
  `comecar/3` usa, com o anfitrião junto dos presentes.
  """
  def todos_prontos?(%__MODULE__{} = estado, usuario_ids) do
    Enum.all?(usuario_ids, &pronto?(estado, &1))
  end

  @doc "As metas da pessoa, na ordem em que foram escritas."
  def metas_de(%__MODULE__{metas: metas}, usuario_id) do
    Enum.filter(metas, &(&1.usuario_id == usuario_id))
  end

  ## Processo

  @doc """
  Inicia o processo da sala, registrado pelo código. Use `abrir/1`: esta função é
  para os supervisores.

  Opções:
    * `:sala` - a `%Sala{}` (obrigatória)
    * `:ms_por_minuto` - quantos milissegundos dura um minuto da sala (padrão:
      60 000). Os testes usam um valor pequeno para as fases acabarem rápido.
    * `:gravar` - a função que grava o resultado no fim da sessão (padrão:
      `&NexoFoco.Sessoes.registrar_sessao/2`). Os testes do processo trocam por uma
      que não usa o banco.
  """
  def start_link(opcoes) do
    sala = Keyword.fetch!(opcoes, :sala)
    GenServer.start_link(__MODULE__, opcoes, name: via(sala.codigo))
  end

  @doc """
  Uma sala que cai não é reiniciada (`restart: :temporary`): o estado se perderia
  de qualquer jeito, e reiniciar em sequência derrubaria o `DynamicSupervisor` e,
  com ele, todas as outras salas. O `id` leva o código para que um supervisor
  possa ter várias salas, como nos testes.
  """
  def child_spec(opcoes) do
    sala = Keyword.fetch!(opcoes, :sala)

    %{
      id: {__MODULE__, sala.codigo},
      start: {__MODULE__, :start_link, [opcoes]},
      restart: :temporary
    }
  end

  @impl true
  def init(opcoes) do
    estado = %__MODULE__{
      sala: Keyword.fetch!(opcoes, :sala),
      ms_por_minuto: Keyword.get(opcoes, :ms_por_minuto, 60_000),
      gravar: Keyword.get(opcoes, :gravar, &Sessoes.registrar_sessao/2)
    }

    {:ok, estado}
  end

  @impl true
  def handle_call(:estado, _from, estado), do: {:reply, estado, estado}

  def handle_call({:marcar_pronto, usuario_id, pronto?}, _from, %{fase: :lobby} = estado) do
    prontos =
      if pronto?,
        do: MapSet.put(estado.prontos, usuario_id),
        else: MapSet.delete(estado.prontos, usuario_id)

    mudar(estado, %{estado | prontos: prontos}, :pronto_mudou)
  end

  def handle_call({:marcar_pronto, _usuario_id, _pronto?}, _from, estado),
    do: {:reply, {:error, :ja_comecou}, estado}

  # As metas valem no lobby e na sessão em andamento. Não há cláusula para a sessão
  # terminada: o processo para no mesmo passo em que ela termina.
  def handle_call({:adicionar_meta, usuario_id, titulo}, _from, estado) do
    with {:ok, titulo} <- validar_titulo(titulo),
         :ok <- cabe_mais_uma_meta(estado, usuario_id) do
      meta = %{
        id: estado.proximo_id_meta,
        usuario_id: usuario_id,
        titulo: titulo,
        concluida: false
      }

      estado =
        %{estado | metas: estado.metas ++ [meta], proximo_id_meta: meta.id + 1}
        |> avisar(:metas_mudaram)

      {:reply, {:ok, meta}, estado}
    else
      erro -> {:reply, erro, estado}
    end
  end

  def handle_call({:marcar_meta, usuario_id, meta_id, concluida?}, _from, estado) do
    case buscar_meta(estado, usuario_id, meta_id) do
      nil ->
        {:reply, {:error, :meta_nao_encontrada}, estado}

      meta ->
        metas =
          Enum.map(estado.metas, fn
            %{id: ^meta_id} -> %{meta | concluida: concluida?}
            outra -> outra
          end)

        mudar(estado, %{estado | metas: metas}, :metas_mudaram)
    end
  end

  def handle_call({:remover_meta, usuario_id, meta_id}, _from, %{fase: :lobby} = estado) do
    case buscar_meta(estado, usuario_id, meta_id) do
      nil ->
        {:reply, {:error, :meta_nao_encontrada}, estado}

      meta ->
        %{estado | metas: List.delete(estado.metas, meta)}
        |> responder(:metas_mudaram)
    end
  end

  def handle_call({:remover_meta, _usuario_id, _meta_id}, _from, estado),
    do: {:reply, {:error, :ja_comecou}, estado}

  # Primeiro a fase, depois quem pede, depois quem está pronto
  def handle_call({:comecar, usuario_id, presentes}, _from, %{fase: :lobby} = estado) do
    cond do
      usuario_id != estado.sala.anfitriao_id ->
        {:reply, {:error, :so_o_anfitriao}, estado}

      not todos_prontos?(estado, [usuario_id | presentes]) ->
        {:reply, {:error, :faltam_prontos}, estado}

      true ->
        agora = DateTime.utc_now()

        %{estado | iniciada_em: agora, participantes: MapSet.new([usuario_id | presentes])}
        |> entrar_na_fase(:foco, agora, agora)
        |> responder(:comecou)
    end
  end

  def handle_call({:comecar, _usuario_id, _presentes}, _from, estado),
    do: {:reply, {:error, :ja_comecou}, estado}

  # Ninguém vê os participantes na tela, então entrar nessa lista não avisa ninguém
  def handle_call({:participar, usuario_id}, _from, %{fase: fase} = estado)
      when fase in @em_andamento do
    {:reply, :ok, %{estado | participantes: MapSet.put(estado.participantes, usuario_id)}}
  end

  def handle_call({:participar, _usuario_id}, _from, estado), do: {:reply, :ok, estado}

  def handle_call(_comando, _from, %{fase: fase} = estado) when fase not in @em_andamento do
    {:reply, {:error, :nao_esta_em_andamento}, estado}
  end

  def handle_call(:pausar, _from, %{pausada_em: nil} = estado) do
    %{estado | pausada_em: DateTime.utc_now(), alarme: nil}
    |> responder(:pausou)
  end

  def handle_call(:pausar, _from, estado), do: {:reply, :ok, estado}

  def handle_call(:retomar, _from, %{pausada_em: nil} = estado), do: {:reply, :ok, estado}

  def handle_call(:retomar, _from, estado) do
    agora = DateTime.utc_now()
    parada = DateTime.diff(agora, estado.pausada_em, :microsecond)

    %{
      estado
      | fase_inicio: DateTime.add(estado.fase_inicio, parada, :microsecond),
        fase_fim: DateTime.add(estado.fase_fim, parada, :microsecond),
        pausada_em: nil
    }
    |> agendar_fim(agora)
    |> responder(:retomou)
  end

  def handle_call({:pular, de}, _from, estado) do
    if de in [nil, {estado.fase, estado.ciclo}] do
      agora = DateTime.utc_now()

      %{estado | fases_puladas: estado.fases_puladas + 1}
      |> avancar(agora, agora)
      |> responder(:pulou)
    else
      {:reply, {:error, :outra_fase}, estado}
    end
  end

  def handle_call({:encerrar, usuario_id}, _from, estado) do
    if usuario_id == estado.sala.anfitriao_id do
      agora = DateTime.utc_now()

      estado
      |> contar_foco(agora)
      |> terminar(:encerrada, agora)
      |> responder(:encerrou)
    else
      {:reply, {:error, :so_o_anfitriao}, estado}
    end
  end

  # O aviso de fim de fase só vale se for o último agendado (o `alarme` do estado).
  # Pausar, retomar, pular e encerrar trocam ou apagam o `alarme`, então um aviso
  # antigo, mesmo que já esteja na caixa de mensagens, cai na cláusula de baixo.
  @impl true
  def handle_info({:fim_da_fase, alarme}, %{alarme: alarme} = estado) do
    # A próxima fase começa no horário marcado, e não na hora em que o aviso chegou,
    # para os atrasos não se somarem ao longo da sessão.
    estado =
      estado
      |> contar_ciclo()
      |> avancar(estado.fase_fim, DateTime.utc_now())
      |> gravar_se_terminou()
      |> avisar(:fase_mudou)

    if terminada?(estado), do: {:stop, :normal, estado}, else: {:noreply, estado}
  end

  def handle_info({:fim_da_fase, _alarme_antigo}, estado), do: {:noreply, estado}

  ## Metas

  defp validar_titulo(titulo) do
    titulo = String.trim(titulo)

    cond do
      titulo == "" -> {:error, :titulo_vazio}
      String.length(titulo) > @titulo_max -> {:error, :titulo_longo}
      true -> {:ok, titulo}
    end
  end

  defp cabe_mais_uma_meta(estado, usuario_id) do
    if length(metas_de(estado, usuario_id)) < @metas_max,
      do: :ok,
      else: {:error, :metas_demais}
  end

  # A meta com esse id, se for da pessoa. A de outra pessoa conta como não encontrada.
  defp buscar_meta(estado, usuario_id, meta_id) do
    Enum.find(estado.metas, &(&1.id == meta_id and &1.usuario_id == usuario_id))
  end

  ## Trocas de fase

  # Só o foco que vai até o fim do tempo conta como ciclo concluído (pular não conta).
  defp contar_ciclo(%{fase: :foco} = estado),
    do: %{estado | ciclos_concluidos: estado.ciclos_concluidos + 1}

  defp contar_ciclo(estado), do: estado

  # Passa da fase atual para a próxima. `momento` é quando a fase atual acabou: o
  # horário marcado (fim do tempo) ou agora (pular).
  defp avancar(estado, momento, agora) do
    estado = contar_foco(estado, momento)

    case estado do
      %{fase: :foco, ciclo: ciclo, sala: %{ciclos: ciclo}} ->
        terminar(estado, :concluida, momento)

      %{fase: :foco} ->
        entrar_na_fase(estado, :intervalo, momento, agora)

      %{fase: :intervalo} ->
        entrar_na_fase(%{estado | ciclo: estado.ciclo + 1}, :foco, momento, agora)
    end
  end

  # Começa `fase` em `momento`. Com o relógio pausado, a fase começa pausada, com o
  # tempo cheio, e o aviso de fim só é agendado ao retomar.
  defp entrar_na_fase(estado, fase, momento, agora) do
    estado = %{
      estado
      | fase: fase,
        fase_inicio: momento,
        fase_fim: DateTime.add(momento, duracao_ms(estado, fase), :millisecond)
    }

    if pausada?(estado) do
      %{estado | pausada_em: momento, alarme: nil}
    else
      agendar_fim(estado, agora)
    end
  end

  defp agendar_fim(estado, agora) do
    alarme = make_ref()
    Process.send_after(self(), {:fim_da_fase, alarme}, restante_ms(estado, agora))
    %{estado | alarme: alarme}
  end

  defp terminar(estado, fase_final, momento) do
    %{
      estado
      | fase: fase_final,
        encerrada_em: momento,
        fase_inicio: nil,
        fase_fim: nil,
        pausada_em: nil,
        alarme: nil
    }
  end

  # Soma ao `foco_segundos` o tempo focado na fase de foco que acaba em `momento`:
  # a duração da fase menos o que faltava (as pausas não contam).
  defp contar_foco(%{fase: :foco} = estado, momento) do
    focado_ms = duracao_ms(estado, :foco) - restante_ms(estado, momento)
    %{estado | foco_segundos: estado.foco_segundos + segundos(estado, focado_ms)}
  end

  defp contar_foco(estado, _momento), do: estado

  defp duracao_ms(estado, :foco), do: estado.sala.foco_min * estado.ms_por_minuto
  defp duracao_ms(estado, :intervalo), do: estado.sala.intervalo_min * estado.ms_por_minuto

  # Milissegundos do relógio da sala em segundos da sala. Com 60 000 ms por minuto,
  # é só dividir por 1000; nos testes, as contas dão os mesmos segundos.
  defp segundos(estado, ms), do: div(ms * 60, estado.ms_por_minuto)

  ## Fim da sessão

  defp terminada?(estado), do: estado.fase in @terminada

  # Grava o resultado antes do último aviso, para ele já levar o id da sessão gravada.
  # Se não der para gravar, o aviso vai sem id, e as abas mostram que deu errado, em
  # vez de ficarem esperando um processo que caiu.
  defp gravar_se_terminou(estado) do
    if terminada?(estado), do: gravar(estado), else: estado
  end

  defp gravar(estado) do
    case estado.gravar.(estado.sala, resultado(estado)) do
      {:ok, sessao} ->
        %{estado | sessao_id: sessao.id}

      {:error, motivo} ->
        Logger.error("Sala #{estado.sala.codigo}: a sessão não foi gravada: #{inspect(motivo)}")
        estado
    end
  rescue
    erro ->
      Logger.error(
        "Sala #{estado.sala.codigo}: a sessão não foi gravada: " <>
          Exception.message(erro)
      )

      estado
  end

  # O resultado no formato de NexoFoco.Sessoes.registrar_sessao/2. As metas de quem
  # escreveu no lobby e saiu antes do começo ficam de fora, como a pessoa.
  defp resultado(estado) do
    %{
      iniciada_em: estado.iniciada_em,
      encerrada_em: estado.encerrada_em,
      motivo: Atom.to_string(estado.fase),
      ciclos_concluidos: estado.ciclos_concluidos,
      fases_puladas: estado.fases_puladas,
      foco_segundos: estado.foco_segundos,
      participantes: MapSet.to_list(estado.participantes),
      metas:
        for meta <- estado.metas, MapSet.member?(estado.participantes, meta.usuario_id) do
          Map.take(meta, [:usuario_id, :titulo, :concluida])
        end
    }
  end

  ## Respostas e avisos

  # Responde ao comando e avisa todo mundo. Se o comando terminou a sessão, grava o
  # resultado e para o processo depois de responder.
  defp responder(estado, evento) do
    estado = estado |> gravar_se_terminou() |> avisar(evento)

    if terminada?(estado), do: {:stop, :normal, :ok, estado}, else: {:reply, :ok, estado}
  end

  # Um comando que não muda nada (marcar de novo o que já estava marcado) responde
  # `:ok` sem avisar ninguém.
  defp mudar(estado, estado, _evento), do: {:reply, :ok, estado}
  defp mudar(_estado, novo_estado, evento), do: responder(novo_estado, evento)

  defp avisar(estado, evento) do
    Phoenix.PubSub.broadcast(
      NexoFoco.PubSub,
      topico(estado.sala.codigo),
      {:sala_ao_vivo, evento, estado}
    )

    estado
  end

  # `:noproc`: a sala não está aberta. `:normal`: ela parou no fim da sessão enquanto o
  # pedido esperava na fila.
  defp chamar(codigo, mensagem) do
    GenServer.call(via(codigo), mensagem)
  catch
    :exit, {motivo, _} when motivo in [:noproc, :normal] -> {:error, :sala_fechada}
  end

  defp via(codigo), do: {:via, Registry, {@registry, codigo}}
end
