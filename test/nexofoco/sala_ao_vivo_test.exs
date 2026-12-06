defmodule NexoFoco.SalaAoVivoTest do
  # O processo da sala não usa o banco: estes testes rodam sem o PostgreSQL.
  use ExUnit.Case, async: true

  alias NexoFoco.SalaAoVivo
  alias NexoFoco.Salas.Sala

  # Nos testes, um minuto da sala dura 60 ms. Uma fase de 1 minuto acaba em 60 ms,
  # e um segundo da sala é 1 ms, então as contas de segundos são as de uma sala real.
  @ms_por_minuto 60

  # Tempo máximo para esperar um aviso da sala
  @espera 1_000

  defp sala(attrs) do
    struct!(
      Sala,
      Map.merge(
        %{
          id: System.unique_integer([:positive]),
          codigo: "T#{System.unique_integer([:positive])}",
          nome: "Sala de teste",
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
  defp iniciar_sala(attrs \\ %{}) do
    sala = sala(attrs)
    :ok = SalaAoVivo.inscrever(sala.codigo)
    start_supervised!({SalaAoVivo, sala: sala, ms_por_minuto: @ms_por_minuto})
    sala.codigo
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
      assert SalaAoVivo.comecar("FECHADA") == {:error, :sala_fechada}
      assert SalaAoVivo.pausar("FECHADA") == {:error, :sala_fechada}
    end
  end

  describe "comecar/1" do
    test "sai do lobby para o foco do ciclo 1, com o início e o fim da fase" do
      codigo = iniciar_sala(foco_min: 5)

      assert SalaAoVivo.comecar(codigo) == :ok
      assert_receive {:sala_ao_vivo, :comecou, %SalaAoVivo{} = estado}

      assert estado.fase == :foco
      assert estado.ciclo == 1
      assert estado.iniciada_em == estado.fase_inicio
      assert duracao_ms(estado) == 5 * @ms_por_minuto
      assert SalaAoVivo.estado(codigo) == estado
    end

    test "não começa duas vezes" do
      codigo = iniciar_sala(foco_min: 5)
      :ok = SalaAoVivo.comecar(codigo)

      assert SalaAoVivo.comecar(codigo) == {:error, :ja_comecou}
    end

    test "os outros comandos só valem depois de começar" do
      codigo = iniciar_sala()

      for comando <- [:pausar, :retomar, :pular, :encerrar] do
        assert apply(SalaAoVivo, comando, [codigo]) == {:error, :nao_esta_em_andamento}
      end

      refute_received {:sala_ao_vivo, _, _}
    end
  end

  describe "trocas de fase pelo horário" do
    test "foco, intervalo, foco e conclusão, sem ninguém mexer" do
      codigo = iniciar_sala(foco_min: 1, intervalo_min: 2, ciclos: 2)
      :ok = SalaAoVivo.comecar(codigo)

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
      :ok = SalaAoVivo.comecar(codigo)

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
      :ok = SalaAoVivo.comecar(codigo)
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
      :ok = SalaAoVivo.comecar(codigo)

      assert SalaAoVivo.retomar(codigo) == :ok
      :ok = SalaAoVivo.pausar(codigo)
      assert SalaAoVivo.pausar(codigo) == :ok

      assert_receive {:sala_ao_vivo, :pausou, _}
      refute_receive {:sala_ao_vivo, :pausou, _}
      refute_received {:sala_ao_vivo, :retomou, _}
    end
  end

  describe "pular/1" do
    test "pular o foco vai para o intervalo, conta a fase pulada e não conta o ciclo" do
      codigo = iniciar_sala(foco_min: 5, intervalo_min: 5)
      :ok = SalaAoVivo.comecar(codigo)

      assert SalaAoVivo.pular(codigo) == :ok
      assert_receive {:sala_ao_vivo, :pulou, estado}

      assert %{fase: :intervalo, ciclo: 1, fases_puladas: 1, ciclos_concluidos: 0} = estado
      assert duracao_ms(estado) == 5 * @ms_por_minuto
    end

    test "pular o intervalo começa o foco do próximo ciclo" do
      codigo = iniciar_sala(foco_min: 5, intervalo_min: 5)
      :ok = SalaAoVivo.comecar(codigo)
      :ok = SalaAoVivo.pular(codigo)
      :ok = SalaAoVivo.pular(codigo)

      assert_receive {:sala_ao_vivo, :pulou, %{fase: :intervalo}}
      assert_receive {:sala_ao_vivo, :pulou, %{fase: :foco, ciclo: 2, fases_puladas: 2}}
    end

    test "pular o foco do último ciclo conclui a sessão" do
      codigo = iniciar_sala(foco_min: 5, ciclos: 1)
      :ok = SalaAoVivo.comecar(codigo)

      :ok = SalaAoVivo.pular(codigo)
      assert_receive {:sala_ao_vivo, :pulou, estado}

      assert %{fase: :concluida, ciclos_concluidos: 0, fases_puladas: 1} = estado
      assert %DateTime{} = estado.encerrada_em
    end

    test "com o relógio pausado, a próxima fase começa pausada e com o tempo cheio" do
      codigo = iniciar_sala(foco_min: 5, intervalo_min: 2)
      :ok = SalaAoVivo.comecar(codigo)
      :ok = SalaAoVivo.pausar(codigo)

      :ok = SalaAoVivo.pular(codigo)
      assert_receive {:sala_ao_vivo, :pulou, estado}

      assert estado.fase == :intervalo
      assert SalaAoVivo.pausada?(estado)
      assert SalaAoVivo.restante_ms(estado) == 2 * @ms_por_minuto
      refute_receive {:sala_ao_vivo, :fase_mudou, _}, 200
    end
  end

  describe "encerrar/1" do
    test "encerra no meio do foco, guarda o foco feito e para o relógio" do
      codigo = iniciar_sala(foco_min: 5)
      :ok = SalaAoVivo.comecar(codigo)
      assert_receive {:sala_ao_vivo, :comecou, _}

      assert SalaAoVivo.encerrar(codigo) == :ok
      assert_receive {:sala_ao_vivo, :encerrou, estado}

      assert %{fase: :encerrada, ciclos_concluidos: 0, fase_fim: nil} = estado
      assert %DateTime{} = estado.encerrada_em
      assert estado.foco_segundos in 0..300

      # O aviso de fim do foco, que estava agendado, não troca mais nada
      refute_receive {:sala_ao_vivo, _, _}, 400
      assert SalaAoVivo.pular(codigo) == {:error, :nao_esta_em_andamento}
    end
  end

  describe "isolamento" do
    test "derrubar uma sala não afeta as outras" do
      {codigo_a, pid_a} = abrir_sala()
      {codigo_b, pid_b} = abrir_sala()
      supervisor = Process.whereis(NexoFoco.SalaAoVivo.Supervisor)
      :ok = SalaAoVivo.comecar(codigo_b)
      antes = SalaAoVivo.estado(codigo_b)

      ref = Process.monitor(pid_a)
      Process.exit(pid_a, :kill)
      assert_receive {:DOWN, ^ref, :process, ^pid_a, :killed}

      # A sala derrubada some e não é reiniciada
      assert SalaAoVivo.buscar(codigo_a) == nil
      assert SalaAoVivo.comecar(codigo_a) == {:error, :sala_fechada}

      # A outra sala e o supervisor continuam iguais
      assert Process.whereis(NexoFoco.SalaAoVivo.Supervisor) == supervisor
      assert SalaAoVivo.buscar(codigo_b) == pid_b
      assert SalaAoVivo.estado(codigo_b) == antes
      assert SalaAoVivo.pausar(codigo_b) == :ok
    end

    test "a sala derrubada pode ser aberta de novo, no lobby" do
      {codigo, pid} = abrir_sala()
      :ok = SalaAoVivo.comecar(codigo)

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
