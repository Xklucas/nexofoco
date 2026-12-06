defmodule NexoFoco.SalaAoVivo do
  @moduledoc """
  O processo de uma sala ao vivo: a fonte de verdade do relógio da sessão.

  Cada sala aberta roda num `GenServer` próprio, iniciado pelo `DynamicSupervisor`
  `NexoFoco.SalaAoVivo.Supervisor` e achado pelo código no `Registry`
  `NexoFoco.SalaAoVivo.Registry`. Se uma sala cai, as outras continuam, e ela não é
  reiniciada: o próximo `abrir/1` começa uma sala nova, no lobby.

  O estado (`%SalaAoVivo{}`) guarda a fase, o ciclo, os horários de início e fim da
  fase, quem está pronto e as metas, além dos números que vão para o resumo.

  ## Fases

      :lobby → :foco → :intervalo → :foco → ... → foco do último ciclo → :concluida

  O foco do último ciclo não tem intervalo depois: quando acaba, a sessão fica
  `:concluida`. Com a sessão em andamento (`:foco` ou `:intervalo`), `encerrar/1`
  leva a `:encerrada`. A pausa não é uma fase: o relógio para e `pausada_em` diz
  desde quando.

  A fase troca sozinha no horário de `fase_fim`, com `Process.send_after/3`.

  ## Avisos

  Cada mudança é avisada pelo `Phoenix.PubSub`, no tópico `topico(codigo)`, com a
  mensagem `{:sala_ao_vivo, evento, %SalaAoVivo{}}`. O `evento` diz o que causou a
  mudança, e o estado é o novo:

    * `:comecou` - o anfitrião começou a sessão
    * `:pausou` e `:retomou` - o relógio parou ou voltou a andar
    * `:pulou` - alguém pulou a fase
    * `:fase_mudou` - o tempo da fase acabou
    * `:encerrou` - o anfitrião encerrou antes do fim

  Quem quer saber se a sessão terminou olha `fase` (`:concluida` ou `:encerrada`),
  porque pular o foco do último ciclo e o fim do tempo dele também a concluem.
  """
  use GenServer

  alias NexoFoco.Salas.Sala

  @registry NexoFoco.SalaAoVivo.Registry
  @supervisor NexoFoco.SalaAoVivo.Supervisor

  @em_andamento [:foco, :intervalo]

  @typedoc "A fase da sessão. A pausa não é uma fase: veja `pausada?/1`."
  @type fase :: :lobby | :foco | :intervalo | :concluida | :encerrada

  @typedoc """
  O estado da sala:

    * `sala` - a `%Sala{}` com o ritmo (`foco_min`, `intervalo_min`, `ciclos`)
    * `fase` e `ciclo` - onde a sessão está; `ciclo` vai de 1 a `sala.ciclos`
    * `fase_inicio` e `fase_fim` - quando a fase começou e quando vai acabar (UTC).
      Com o relógio pausado, os dois são empurrados para a frente ao retomar.
    * `pausada_em` - desde quando o relógio está parado, ou `nil` se está andando
    * `prontos` - os `usuario_id` de quem marcou "Estou pronto"
    * `metas` - as metas da sessão, no formato de `NexoFoco.Sessoes.registrar_sessao/2`
      (`%{usuario_id, titulo, concluida}`). Os comandos que mudam `prontos` e `metas`
      chegam com o lobby, na C3 (#16).
    * `iniciada_em`, `encerrada_em`, `ciclos_concluidos`, `fases_puladas` e
      `foco_segundos` - os números do resumo da sessão
    * `ms_por_minuto` e `alarme` - uso interno: quantos milissegundos dura um minuto
      da sala (60 000, menos nos testes) e a referência do aviso de fim de fase
  """
  @type t :: %__MODULE__{
          sala: %Sala{},
          fase: fase(),
          ciclo: pos_integer(),
          fase_inicio: DateTime.t() | nil,
          fase_fim: DateTime.t() | nil,
          pausada_em: DateTime.t() | nil,
          prontos: MapSet.t(integer()),
          metas: [map()],
          iniciada_em: DateTime.t() | nil,
          encerrada_em: DateTime.t() | nil,
          ciclos_concluidos: non_neg_integer(),
          fases_puladas: non_neg_integer(),
          foco_segundos: non_neg_integer(),
          ms_por_minuto: pos_integer(),
          alarme: reference() | nil
        }

  defstruct sala: nil,
            fase: :lobby,
            ciclo: 1,
            fase_inicio: nil,
            fase_fim: nil,
            pausada_em: nil,
            prontos: MapSet.new(),
            metas: [],
            iniciada_em: nil,
            encerrada_em: nil,
            ciclos_concluidos: 0,
            fases_puladas: 0,
            foco_segundos: 0,
            ms_por_minuto: 60_000,
            alarme: nil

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

  ## Comandos

  @doc """
  Começa a sessão: sai do lobby para o foco do ciclo 1.

  Devolve `:ok`, `{:error, :ja_comecou}` ou `{:error, :sala_fechada}`.
  """
  def comecar(codigo), do: chamar(codigo, :comecar)

  @doc """
  Para o relógio. Pausar uma sala já pausada não muda nada e também devolve `:ok`.

  Os comandos `pausar/1`, `retomar/1`, `pular/1` e `encerrar/1` só valem com a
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
  """
  def pular(codigo), do: chamar(codigo, :pular)

  @doc """
  Encerra a sessão antes do fim: a fase vira `:encerrada` e o relógio para.
  """
  def encerrar(codigo), do: chamar(codigo, :encerrar)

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

  ## Processo

  @doc """
  Inicia o processo da sala, registrado pelo código. Use `abrir/1`: esta função é
  para os supervisores.

  Opções:
    * `:sala` - a `%Sala{}` (obrigatória)
    * `:ms_por_minuto` - quantos milissegundos dura um minuto da sala (padrão:
      60 000). Os testes usam um valor pequeno para as fases acabarem rápido.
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
      ms_por_minuto: Keyword.get(opcoes, :ms_por_minuto, 60_000)
    }

    {:ok, estado}
  end

  @impl true
  def handle_call(:estado, _from, estado), do: {:reply, estado, estado}

  def handle_call(:comecar, _from, %{fase: :lobby} = estado) do
    agora = DateTime.utc_now()

    %{estado | iniciada_em: agora}
    |> entrar_na_fase(:foco, agora, agora)
    |> responder(:comecou)
  end

  def handle_call(:comecar, _from, estado), do: {:reply, {:error, :ja_comecou}, estado}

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

  def handle_call(:pular, _from, estado) do
    agora = DateTime.utc_now()

    %{estado | fases_puladas: estado.fases_puladas + 1}
    |> avancar(agora, agora)
    |> responder(:pulou)
  end

  def handle_call(:encerrar, _from, estado) do
    agora = DateTime.utc_now()

    estado
    |> contar_foco(agora)
    |> terminar(:encerrada, agora)
    |> responder(:encerrou)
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
      |> avisar(:fase_mudou)

    {:noreply, estado}
  end

  def handle_info({:fim_da_fase, _alarme_antigo}, estado), do: {:noreply, estado}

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

  ## Respostas e avisos

  defp responder(estado, evento) do
    {:reply, :ok, avisar(estado, evento)}
  end

  defp avisar(estado, evento) do
    Phoenix.PubSub.broadcast(
      NexoFoco.PubSub,
      topico(estado.sala.codigo),
      {:sala_ao_vivo, evento, estado}
    )

    estado
  end

  defp chamar(codigo, mensagem) do
    GenServer.call(via(codigo), mensagem)
  catch
    :exit, {:noproc, _} -> {:error, :sala_fechada}
  end

  defp via(codigo), do: {:via, Registry, {@registry, codigo}}
end
