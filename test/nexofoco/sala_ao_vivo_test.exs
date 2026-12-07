defmodule NexoFoco.SalaAoVivoTest do
  # Estes testes rodam sem o PostgreSQL: no fim da sessão, a sala grava o resultado
  # com gravar_no_teste/0, no lugar de NexoFoco.Sessoes.registrar_sessao/2. A gravação
  # de verdade é testada em sessoes_test.exs e, com a sala, em sala_live_test.exs.
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias NexoFoco.SalaAoVivo
  alias NexoFoco.Salas.Sala

  # Nos testes, um minuto da sala dura 60 ms. Uma fase de 1 minuto acaba em 60 ms,
  # e um segundo da sala é 1 ms, então as contas de segundos são as de uma sala real.
  @ms_por_minuto 60

  # Tempo máximo para esperar um aviso da sala
  @espera 1_000

  # O anfitrião das salas de teste e três participantes (os usuario_id)
  @anfitriao 1
  @bia 2
  @caio 3
  @dani 4

  # O id da sessão "gravada" por gravar_no_teste/0
  @sessao_id 42

  defp sala(attrs) do
    struct!(
      Sala,
      Map.merge(
        %{
          id: System.unique_integer([:positive]),
          codigo: "T#{System.unique_integer([:positive])}",
          nome: "Sala de teste",
          anfitriao_id: @anfitriao,
          foco_min: 1,
          intervalo_min: 1,
          ciclos: 2
        },
        Map.new(attrs)
      )
    )
  end

  # Inicia a sala sob o supervisor do teste, já inscrito nos avisos dela, e devolve o
  # código. Cada teste usa um código novo, então os testes não veem as salas uns dos outros.
  # `opcoes` vão para o processo, como `gravar:`.
  defp iniciar_sala(attrs \\ %{}, opcoes \\ []) do
    sala = sala(attrs)
    :ok = SalaAoVivo.inscrever(sala.codigo)

    opcoes =
      Keyword.merge(
        [sala: sala, ms_por_minuto: @ms_por_minuto, gravar: gravar_no_teste()],
        opcoes
      )

    start_supervised!({SalaAoVivo, opcoes})
    sala.codigo
  end

  # Grava sem o banco: manda o que a sala gravaria para o teste e devolve uma sessão
  # com o id @sessao_id
  defp gravar_no_teste do
    teste = self()

    fn sala, resultado ->
      send(teste, {:gravou, sala, resultado})
      {:ok, %{id: @sessao_id}}
    end
  end

  # Abre a sala pelo DynamicSupervisor da aplicação, como o site faz, e a fecha no fim
  defp abrir_sala(attrs \\ %{}) do
    sala = sala(attrs)
    {:ok, pid} = SalaAoVivo.abrir(sala)
    fechar_no_fim(pid)
    {sala.codigo, pid}
  end

  # As salas do DynamicSupervisor da aplicação não morrem com o teste: fecha no fim
  defp fechar_no_fim(pid) do
    on_exit(fn -> DynamicSupervisor.terminate_child(NexoFoco.SalaAoVivo.Supervisor, pid) end)
  end

  # Começa a sessão como o site faz: o anfitrião, sozinho na sala, marca que está
  # pronto e começa. O aviso de "pronto" sai da caixa de mensagens, para os testes do
  # relógio verem só os avisos dele. Ele já chegou quando marcar_pronto/3 responde,
  # porque a sala avisa antes de responder.
  defp comecar(codigo) do
    :ok = SalaAoVivo.marcar_pronto(codigo, @anfitriao, true)

    receive do
      {:sala_ao_vivo, :pronto_mudou, _estado} -> :ok
    after
      0 -> :ok
    end

    SalaAoVivo.comecar(codigo, @anfitriao, [])
  end

  defp duracao_ms(%SalaAoVivo{fase_inicio: inicio, fase_fim: fim}) do
    DateTime.diff(fim, inicio, :millisecond)
  end

  describe "abrir/1 e buscar/1" do
    test "abre um processo por código, no DynamicSupervisor, e devolve o mesmo depois" do
      {codigo, pid} = abrir_sala()

      assert {:ok, ^pid} = SalaAoVivo.abrir(sala(codigo: codigo))
      assert SalaAoVivo.buscar(codigo) == pid

      filhos = DynamicSupervisor.which_children(NexoFoco.SalaAoVivo.Supervisor)
      assert Enum.any?(filhos, fn {_, filho, _, _} -> filho == pid end)
    end

    test "salas diferentes ficam em processos diferentes" do
      {_codigo, pid1} = abrir_sala()
      {_codigo, pid2} = abrir_sala()

      assert pid1 != pid2
    end

    test "a sala começa no lobby" do
      codigo = iniciar_sala()

      assert %SalaAoVivo{fase: :lobby, ciclo: 1, fase_fim: nil} = SalaAoVivo.estado(codigo)
    end

    test "uma sala fechada não tem processo nem estado e recusa os comandos" do
      assert SalaAoVivo.buscar("FECHADA") == nil
      assert SalaAoVivo.estado("FECHADA") == nil
      assert SalaAoVivo.comecar("FECHADA", @anfitriao, []) == {:error, :sala_fechada}
      assert SalaAoVivo.marcar_pronto("FECHADA", @anfitriao, true) == {:error, :sala_fechada}
      assert SalaAoVivo.adicionar_meta("FECHADA", @anfitriao, "Ler") == {:error, :sala_fechada}
      assert SalaAoVivo.pausar("FECHADA") == {:error, :sala_fechada}
    end
  end

  describe "comecar/3" do
    test "sai do lobby para o foco do ciclo 1, com o início e o fim da fase" do
      codigo = iniciar_sala(foco_min: 5)

      assert comecar(codigo) == :ok
      assert_receive {:sala_ao_vivo, :comecou, %SalaAoVivo{} = estado}

      assert estado.fase == :foco
      assert estado.ciclo == 1
      assert estado.iniciada_em == estado.fase_inicio
      assert duracao_ms(estado) == 5 * @ms_por_minuto
      assert SalaAoVivo.estado(codigo) == estado
    end

    test "não começa duas vezes" do
      codigo = iniciar_sala(foco_min: 5)
      :ok = comecar(codigo)

      assert SalaAoVivo.comecar(codigo, @anfitriao, []) == {:error, :ja_comecou}
    end

    test "os outros comandos só valem depois de começar" do
      codigo = iniciar_sala()

      for comando <- [:pausar, :retomar, :pular] do
        assert apply(SalaAoVivo, comando, [codigo]) == {:error, :nao_esta_em_andamento}
      end

      assert SalaAoVivo.encerrar(codigo, @anfitriao) == {:error, :nao_esta_em_andamento}
      refute_received {:sala_ao_vivo, _, _}
    end
  end

  describe "comecar/3: quem começa e quando" do
    test "só o anfitrião começa" do
      codigo = iniciar_sala()
      :ok = SalaAoVivo.marcar_pronto(codigo, @anfitriao, true)
      :ok = SalaAoVivo.marcar_pronto(codigo, @bia, true)

      assert SalaAoVivo.comecar(codigo, @bia, [@anfitriao]) == {:error, :so_o_anfitriao}

      assert %SalaAoVivo{fase: :lobby} = SalaAoVivo.estado(codigo)
      refute_received {:sala_ao_vivo, :comecou, _}
    end

    test "só começa com todos os presentes prontos, o anfitrião junto" do
      codigo = iniciar_sala()

      # Ninguém pronto, depois só a Bia, depois só o anfitrião
      assert SalaAoVivo.comecar(codigo, @anfitriao, [@bia]) == {:error, :faltam_prontos}
      :ok = SalaAoVivo.marcar_pronto(codigo, @bia, true)
      assert SalaAoVivo.comecar(codigo, @anfitriao, [@bia]) == {:error, :faltam_prontos}
      :ok = SalaAoVivo.marcar_pronto(codigo, @bia, false)
      :ok = SalaAoVivo.marcar_pronto(codigo, @anfitriao, true)
      assert SalaAoVivo.comecar(codigo, @anfitriao, [@bia]) == {:error, :faltam_prontos}
      refute_received {:sala_ao_vivo, :comecou, _}

      :ok = SalaAoVivo.marcar_pronto(codigo, @bia, true)
      assert SalaAoVivo.comecar(codigo, @anfitriao, [@bia]) == :ok
      assert_receive {:sala_ao_vivo, :comecou, %{fase: :foco}}
    end

    test "quem não está na sala não conta" do
      codigo = iniciar_sala()
      :ok = SalaAoVivo.marcar_pronto(codigo, @anfitriao, true)
      :ok = SalaAoVivo.marcar_pronto(codigo, @bia, true)

      # O Caio não marcou, mas não está entre os presentes
      assert SalaAoVivo.comecar(codigo, @anfitriao, [@anfitriao, @bia]) == :ok
    end
  end

  describe "marcar_pronto/3" do
    test "marca e desmarca, avisando todo mundo" do
      codigo = iniciar_sala()

      assert SalaAoVivo.marcar_pronto(codigo, @bia, true) == :ok
      assert_receive {:sala_ao_vivo, :pronto_mudou, estado}
      assert SalaAoVivo.pronto?(estado, @bia)
      refute SalaAoVivo.pronto?(estado, @anfitriao)

      assert SalaAoVivo.marcar_pronto(codigo, @bia, false) == :ok
      assert_receive {:sala_ao_vivo, :pronto_mudou, estado}
      refute SalaAoVivo.pronto?(estado, @bia)
    end

    test "marcar de novo o que já estava marcado não avisa ninguém" do
      codigo = iniciar_sala()
      :ok = SalaAoVivo.marcar_pronto(codigo, @bia, true)
      assert_receive {:sala_ao_vivo, :pronto_mudou, _}

      assert SalaAoVivo.marcar_pronto(codigo, @bia, true) == :ok
      assert SalaAoVivo.marcar_pronto(codigo, @caio, false) == :ok
      refute_received {:sala_ao_vivo, _, _}
    end

    test "depois de começar, ninguém muda mais" do
      codigo = iniciar_sala()
      :ok = comecar(codigo)

      assert SalaAoVivo.marcar_pronto(codigo, @bia, true) == {:error, :ja_comecou}
      assert SalaAoVivo.marcar_pronto(codigo, @anfitriao, false) == {:error, :ja_comecou}
    end
  end

  describe "metas" do
    test "adicionar devolve a meta, sem os espaços das pontas, e avisa todo mundo" do
      codigo = iniciar_sala()

      assert {:ok, meta} = SalaAoVivo.adicionar_meta(codigo, @bia, "  Ler o capítulo 3  ")
      assert %{titulo: "Ler o capítulo 3", usuario_id: @bia, concluida: false} = meta

      assert_receive {:sala_ao_vivo, :metas_mudaram, estado}
      assert estado.metas == [meta]
    end

    test "cada meta tem um id próprio, e as de cada pessoa ficam na ordem em que vieram" do
      codigo = iniciar_sala()
      {:ok, primeira} = SalaAoVivo.adicionar_meta(codigo, @bia, "Resumo")
      {:ok, do_caio} = SalaAoVivo.adicionar_meta(codigo, @caio, "Lista 2")
      {:ok, segunda} = SalaAoVivo.adicionar_meta(codigo, @bia, "Exercícios")

      assert Enum.uniq([primeira.id, do_caio.id, segunda.id]) |> length() == 3

      estado = SalaAoVivo.estado(codigo)
      assert SalaAoVivo.metas_de(estado, @bia) == [primeira, segunda]
      assert SalaAoVivo.metas_de(estado, @caio) == [do_caio]
    end

    test "recusa título vazio ou com mais de 150 caracteres" do
      codigo = iniciar_sala()

      assert SalaAoVivo.adicionar_meta(codigo, @bia, "   ") == {:error, :titulo_vazio}

      assert SalaAoVivo.adicionar_meta(codigo, @bia, String.duplicate("a", 151)) ==
               {:error, :titulo_longo}

      refute_received {:sala_ao_vivo, _, _}
      assert {:ok, _meta} = SalaAoVivo.adicionar_meta(codigo, @bia, String.duplicate("á", 150))
    end

    test "cada pessoa tem até 20 metas" do
      codigo = iniciar_sala()

      for n <- 1..20 do
        assert {:ok, _meta} = SalaAoVivo.adicionar_meta(codigo, @bia, "Meta #{n}")
      end

      assert SalaAoVivo.adicionar_meta(codigo, @bia, "Meta 21") == {:error, :metas_demais}
      assert {:ok, _meta} = SalaAoVivo.adicionar_meta(codigo, @caio, "Meta 1")
    end

    test "a dona marca, desmarca e remove a meta, avisando todo mundo" do
      codigo = iniciar_sala()
      {:ok, meta} = SalaAoVivo.adicionar_meta(codigo, @bia, "Resumo")
      assert_receive {:sala_ao_vivo, :metas_mudaram, _}

      assert SalaAoVivo.marcar_meta(codigo, @bia, meta.id, true) == :ok
      assert_receive {:sala_ao_vivo, :metas_mudaram, %{metas: [%{concluida: true}]}}

      assert SalaAoVivo.marcar_meta(codigo, @bia, meta.id, false) == :ok
      assert_receive {:sala_ao_vivo, :metas_mudaram, %{metas: [%{concluida: false}]}}

      assert SalaAoVivo.remover_meta(codigo, @bia, meta.id) == :ok
      assert_receive {:sala_ao_vivo, :metas_mudaram, %{metas: []}}
    end

    test "ninguém marca nem remove a meta de outra pessoa" do
      codigo = iniciar_sala()
      {:ok, meta} = SalaAoVivo.adicionar_meta(codigo, @bia, "Resumo")
      assert_receive {:sala_ao_vivo, :metas_mudaram, _}

      assert SalaAoVivo.marcar_meta(codigo, @caio, meta.id, true) ==
               {:error, :meta_nao_encontrada}

      assert SalaAoVivo.remover_meta(codigo, @anfitriao, meta.id) ==
               {:error, :meta_nao_encontrada}

      assert SalaAoVivo.marcar_meta(codigo, @bia, meta.id + 100, true) ==
               {:error, :meta_nao_encontrada}

      refute_received {:sala_ao_vivo, _, _}
      assert SalaAoVivo.estado(codigo).metas == [meta]
    end

    test "com a sessão em andamento, dá para adicionar e marcar, mas não remover" do
      codigo = iniciar_sala()
      :ok = comecar(codigo)

      assert {:ok, meta} = SalaAoVivo.adicionar_meta(codigo, @bia, "Resumo")
      assert SalaAoVivo.marcar_meta(codigo, @bia, meta.id, true) == :ok
      assert SalaAoVivo.remover_meta(codigo, @bia, meta.id) == {:error, :ja_comecou}
    end
  end

  describe "trocas de fase pelo horário" do
    test "foco, intervalo, foco e conclusão, sem ninguém mexer" do
      codigo = iniciar_sala(foco_min: 1, intervalo_min: 2, ciclos: 2)
      :ok = comecar(codigo)

      assert_receive {:sala_ao_vivo, :comecou, foco1}

      assert_receive {:sala_ao_vivo, :fase_mudou, %{fase: :intervalo, ciclo: 1} = intervalo},
                     @espera

      assert_receive {:sala_ao_vivo, :fase_mudou, %{fase: :foco, ciclo: 2} = foco2}, @espera
      assert_receive {:sala_ao_vivo, :fase_mudou, %{fase: :concluida} = fim}, @espera

      # Cada fase dura o que a sala manda e começa no fim marcado da anterior
      assert duracao_ms(intervalo) == 2 * @ms_por_minuto
      assert intervalo.fase_inicio == foco1.fase_fim
      assert foco2.fase_inicio == intervalo.fase_fim
      assert fim.encerrada_em == foco2.fase_fim

      # Os números do resumo: 2 ciclos de 1 minuto de foco
      assert fim.ciclos_concluidos == 2
      assert fim.foco_segundos == 120
      assert fim.fases_puladas == 0
      assert fim.fase_fim == nil

      refute_receive {:sala_ao_vivo, _, _}, 200
    end
  end

  describe "pausar/1 e retomar/1" do
    test "pausar congela o tempo restante, e a fase não troca" do
      codigo = iniciar_sala(foco_min: 5)
      :ok = comecar(codigo)

      assert SalaAoVivo.pausar(codigo) == :ok
      assert_receive {:sala_ao_vivo, :pausou, pausada}

      assert SalaAoVivo.pausada?(pausada)
      restante = SalaAoVivo.restante_ms(pausada)
      daqui_a_uma_hora = DateTime.add(DateTime.utc_now(), 1, :hour)
      assert restante > 0
      assert SalaAoVivo.restante_ms(pausada, daqui_a_uma_hora) == restante

      # Os 5 minutos (300 ms) do foco passam, e ele continua
      refute_receive {:sala_ao_vivo, :fase_mudou, _}, 400
      assert %SalaAoVivo{fase: :foco} = SalaAoVivo.estado(codigo)
    end

    test "retomar continua de onde parou, empurrando o início e o fim da fase" do
      codigo = iniciar_sala(foco_min: 5)
      :ok = comecar(codigo)
      assert_receive {:sala_ao_vivo, :comecou, comecou}

      :ok = SalaAoVivo.pausar(codigo)
      refute_receive {:sala_ao_vivo, :fase_mudou, _}, 100

      assert SalaAoVivo.retomar(codigo) == :ok
      assert_receive {:sala_ao_vivo, :retomou, retomou}

      refute SalaAoVivo.pausada?(retomou)
      assert DateTime.diff(retomou.fase_fim, comecou.fase_fim, :millisecond) >= 100
      assert duracao_ms(retomou) == duracao_ms(comecou)

      assert_receive {:sala_ao_vivo, :fase_mudou, %{fase: :intervalo}}, @espera
    end

    test "pausar duas vezes ou retomar sem pausa não muda nada" do
      codigo = iniciar_sala(foco_min: 5)
      :ok = comecar(codigo)

      assert SalaAoVivo.retomar(codigo) == :ok
      :ok = SalaAoVivo.pausar(codigo)
      assert SalaAoVivo.pausar(codigo) == :ok

      assert_receive {:sala_ao_vivo, :pausou, _}
      refute_receive {:sala_ao_vivo, :pausou, _}
      refute_received {:sala_ao_vivo, :retomou, _}
    end
  end

  describe "pular/2" do
    test "pular o foco vai para o intervalo, conta a fase pulada e não conta o ciclo" do
      codigo = iniciar_sala(foco_min: 5, intervalo_min: 5)
      :ok = comecar(codigo)

      assert SalaAoVivo.pular(codigo) == :ok
      assert_receive {:sala_ao_vivo, :pulou, estado}

      assert %{fase: :intervalo, ciclo: 1, fases_puladas: 1, ciclos_concluidos: 0} = estado
      assert duracao_ms(estado) == 5 * @ms_por_minuto
    end

    test "pular o intervalo começa o foco do próximo ciclo" do
      codigo = iniciar_sala(foco_min: 5, intervalo_min: 5)
      :ok = comecar(codigo)
      :ok = SalaAoVivo.pular(codigo)
      :ok = SalaAoVivo.pular(codigo)

      assert_receive {:sala_ao_vivo, :pulou, %{fase: :intervalo}}
      assert_receive {:sala_ao_vivo, :pulou, %{fase: :foco, ciclo: 2, fases_puladas: 2}}
    end

    test "pular o foco do último ciclo conclui a sessão" do
      codigo = iniciar_sala(foco_min: 5, ciclos: 1)
      :ok = comecar(codigo)

      :ok = SalaAoVivo.pular(codigo)
      assert_receive {:sala_ao_vivo, :pulou, estado}

      assert %{fase: :concluida, ciclos_concluidos: 0, fases_puladas: 1} = estado
      assert %DateTime{} = estado.encerrada_em
    end

    test "com de:, só pula se a sala ainda estiver nessa fase" do
      codigo = iniciar_sala(foco_min: 5, intervalo_min: 5)
      :ok = comecar(codigo)

      # Duas pessoas pedem para pular o foco do ciclo 1 ao mesmo tempo
      assert SalaAoVivo.pular(codigo, de: {:foco, 1}) == :ok
      assert SalaAoVivo.pular(codigo, de: {:foco, 1}) == {:error, :outra_fase}

      assert_receive {:sala_ao_vivo, :pulou, %{fase: :intervalo}}
      refute_receive {:sala_ao_vivo, :pulou, _}
      assert %{fase: :intervalo, fases_puladas: 1} = SalaAoVivo.estado(codigo)

      assert SalaAoVivo.pular(codigo, de: {:intervalo, 1}) == :ok
      assert_receive {:sala_ao_vivo, :pulou, %{fase: :foco, ciclo: 2}}
    end

    test "com o relógio pausado, a próxima fase começa pausada e com o tempo cheio" do
      codigo = iniciar_sala(foco_min: 5, intervalo_min: 2)
      :ok = comecar(codigo)
      :ok = SalaAoVivo.pausar(codigo)

      :ok = SalaAoVivo.pular(codigo)
      assert_receive {:sala_ao_vivo, :pulou, estado}

      assert estado.fase == :intervalo
      assert SalaAoVivo.pausada?(estado)
      assert SalaAoVivo.restante_ms(estado) == 2 * @ms_por_minuto
      refute_receive {:sala_ao_vivo, :fase_mudou, _}, 200
    end
  end

  describe "encerrar/2" do
    test "encerra no meio do foco, guarda o foco feito e para o relógio" do
      codigo = iniciar_sala(foco_min: 5)
      :ok = comecar(codigo)
      assert_receive {:sala_ao_vivo, :comecou, _}

      assert SalaAoVivo.encerrar(codigo, @anfitriao) == :ok
      assert_receive {:sala_ao_vivo, :encerrou, estado}

      assert %{fase: :encerrada, ciclos_concluidos: 0, fase_fim: nil} = estado
      assert %DateTime{} = estado.encerrada_em
      assert estado.foco_segundos in 0..300

      # O aviso de fim do foco, que estava agendado, não chega: a sala parou
      refute_receive {:sala_ao_vivo, _, _}, 400
    end

    test "só o anfitrião encerra" do
      codigo = iniciar_sala(foco_min: 5)
      :ok = comecar(codigo)

      assert SalaAoVivo.encerrar(codigo, @bia) == {:error, :so_o_anfitriao}

      assert %SalaAoVivo{fase: :foco} = SalaAoVivo.estado(codigo)
      refute_received {:gravou, _, _}
    end
  end

  describe "fim da sessão" do
    test "grava o resultado, avisa com o id da sessão gravada e para o processo" do
      codigo = iniciar_sala(foco_min: 5)
      pid = SalaAoVivo.buscar(codigo)
      ref = Process.monitor(pid)
      :ok = comecar(codigo)
      {:ok, meta} = SalaAoVivo.adicionar_meta(codigo, @anfitriao, "Lista 3")
      :ok = SalaAoVivo.marcar_meta(codigo, @anfitriao, meta.id, true)

      :ok = SalaAoVivo.encerrar(codigo, @anfitriao)

      assert_receive {:gravou, %Sala{codigo: ^codigo}, resultado}
      assert_receive {:sala_ao_vivo, :encerrou, %{sessao_id: @sessao_id} = estado}
      assert_receive {:DOWN, ^ref, :process, ^pid, :normal}

      assert resultado == %{
               iniciada_em: estado.iniciada_em,
               encerrada_em: estado.encerrada_em,
               motivo: "encerrada",
               ciclos_concluidos: 0,
               fases_puladas: 0,
               foco_segundos: estado.foco_segundos,
               participantes: [@anfitriao],
               metas: [%{usuario_id: @anfitriao, titulo: "Lista 3", concluida: true}]
             }
    end

    test "o fim do tempo do último foco também grava, como concluída" do
      codigo = iniciar_sala(foco_min: 1, ciclos: 1)
      pid = SalaAoVivo.buscar(codigo)
      ref = Process.monitor(pid)
      :ok = comecar(codigo)

      assert_receive {:sala_ao_vivo, :fase_mudou, %{fase: :concluida, sessao_id: @sessao_id}},
                     @espera

      assert_receive {:gravou, _sala, resultado}
      assert %{motivo: "concluida", ciclos_concluidos: 1, foco_segundos: 60} = resultado
      assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
    end

    test "pular o último foco também grava, como concluída" do
      codigo = iniciar_sala(foco_min: 5, ciclos: 1)
      :ok = comecar(codigo)

      :ok = SalaAoVivo.pular(codigo)

      assert_receive {:gravou, _sala, %{motivo: "concluida", fases_puladas: 1}}
      assert_receive {:sala_ao_vivo, :pulou, %{sessao_id: @sessao_id}}
    end

    test "participam quem estava no começo e quem chegou depois, com as metas dessas pessoas" do
      codigo = iniciar_sala(foco_min: 5)

      # No lobby: a Bia e o Caio escrevem metas, e o Caio sai antes do começo.
      # Participar no lobby não conta: quem participa é decidido no começo.
      {:ok, _} = SalaAoVivo.adicionar_meta(codigo, @bia, "Resumo")
      {:ok, _} = SalaAoVivo.adicionar_meta(codigo, @caio, "Fichamento")
      :ok = SalaAoVivo.participar(codigo, @caio)
      :ok = SalaAoVivo.marcar_pronto(codigo, @anfitriao, true)
      :ok = SalaAoVivo.marcar_pronto(codigo, @bia, true)
      :ok = SalaAoVivo.comecar(codigo, @anfitriao, [@bia])

      # A Dani chega com a sessão em andamento
      :ok = SalaAoVivo.participar(codigo, @dani)
      {:ok, _} = SalaAoVivo.adicionar_meta(codigo, @dani, "Exercícios")
      :ok = SalaAoVivo.encerrar(codigo, @anfitriao)

      assert_receive {:gravou, _sala, resultado}
      assert Enum.sort(resultado.participantes) == [@anfitriao, @bia, @dani]

      assert Enum.map(resultado.metas, &{&1.usuario_id, &1.titulo}) ==
               [{@bia, "Resumo"}, {@dani, "Exercícios"}]
    end

    test "se não der para gravar, avisa sem o id e para mesmo assim" do
      falhas = [
        fn _sala, _resultado -> {:error, :sem_banco} end,
        fn _sala, _resultado -> raise "o banco caiu" end
      ]

      for gravar <- falhas do
        codigo = iniciar_sala(%{foco_min: 5}, gravar: gravar)
        pid = SalaAoVivo.buscar(codigo)
        ref = Process.monitor(pid)
        :ok = comecar(codigo)

        log =
          capture_log(fn ->
            :ok = SalaAoVivo.encerrar(codigo, @anfitriao)
            assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
          end)

        assert log =~ "a sessão não foi gravada"
        assert_receive {:sala_ao_vivo, :encerrou, %{fase: :encerrada, sessao_id: nil}}
      end
    end

    test "depois do fim, a sala está fechada e abre de novo no lobby" do
      codigo = iniciar_sala(foco_min: 5)
      pid = SalaAoVivo.buscar(codigo)
      ref = Process.monitor(pid)
      :ok = comecar(codigo)
      :ok = SalaAoVivo.encerrar(codigo, @anfitriao)
      assert_receive {:DOWN, ^ref, :process, ^pid, :normal}

      assert SalaAoVivo.estado(codigo) == nil
      assert SalaAoVivo.adicionar_meta(codigo, @bia, "Outra") == {:error, :sala_fechada}

      {:ok, novo_pid} = SalaAoVivo.abrir(sala(codigo: codigo))
      fechar_no_fim(novo_pid)

      assert %SalaAoVivo{fase: :lobby, metas: [], sessao_id: nil} = SalaAoVivo.estado(codigo)
    end
  end

  describe "isolamento" do
    test "derrubar uma sala não afeta as outras" do
      {codigo_a, pid_a} = abrir_sala()
      {codigo_b, pid_b} = abrir_sala()
      supervisor = Process.whereis(NexoFoco.SalaAoVivo.Supervisor)
      :ok = comecar(codigo_b)
      antes = SalaAoVivo.estado(codigo_b)

      ref = Process.monitor(pid_a)
      Process.exit(pid_a, :kill)
      assert_receive {:DOWN, ^ref, :process, ^pid_a, :killed}

      # A sala derrubada some e não é reiniciada
      assert SalaAoVivo.buscar(codigo_a) == nil
      assert SalaAoVivo.comecar(codigo_a, @anfitriao, []) == {:error, :sala_fechada}

      # A outra sala e o supervisor continuam iguais
      assert Process.whereis(NexoFoco.SalaAoVivo.Supervisor) == supervisor
      assert SalaAoVivo.buscar(codigo_b) == pid_b
      assert SalaAoVivo.estado(codigo_b) == antes
      assert SalaAoVivo.pausar(codigo_b) == :ok
    end

    test "a sala derrubada pode ser aberta de novo, no lobby" do
      {codigo, pid} = abrir_sala()
      :ok = comecar(codigo)

      ref = Process.monitor(pid)
      Process.exit(pid, :kill)
      assert_receive {:DOWN, ^ref, :process, ^pid, :killed}

      {:ok, novo_pid} = SalaAoVivo.abrir(sala(codigo: codigo))
      fechar_no_fim(novo_pid)

      assert novo_pid != pid
      assert %SalaAoVivo{fase: :lobby} = SalaAoVivo.estado(codigo)
    end
  end
end
