defmodule NexoFocoWeb.SalaHTMLTest do
  use ExUnit.Case, async: true

  alias NexoFoco.Contas.Usuario
  alias NexoFoco.SalaAoVivo
  alias NexoFoco.Salas
  alias NexoFoco.Salas.Sala
  alias NexoFoco.Sessoes.Sessao
  alias NexoFocoWeb.Presence
  alias NexoFocoWeb.SalaHTML

  # O formulário como o template recebe: o changeset depois de uma tentativa de gravar
  # (action preenchido) ou na primeira vez que a página abre (action nil).
  defp formulario(attrs, action) do
    %Sala{}
    |> Salas.change_sala(attrs)
    |> Map.put(:action, action)
    |> Phoenix.Component.to_form()
  end

  # Os templates são funções do módulo HTML: chamamos direto e convertemos o resultado
  # em texto, como no IEx (Unidade 4.2, "Inspecionando a Renderização de Templates").
  defp em_texto(renderizado) do
    renderizado
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  defp pessoa(id, nome, cor \\ "green"), do: %Usuario{id: id, nome: nome, cor: cor}

  # Uma sala montada à mão, sem banco, como Salas.listar_salas/1 devolve: com o anfitrião
  # e as sessões (cada uma com os participantes). Cada sala tem um código novo, para os
  # processos de sala ao vivo de um teste não se misturarem com os de outro.
  defp sala(attrs \\ %{}) do
    struct!(
      Sala,
      Map.merge(
        %{
          nome: "Estruturas de Dados",
          tema: "Computação",
          foco_min: 50,
          intervalo_min: 10,
          ciclos: 1,
          codigo: "T#{System.unique_integer([:positive])}",
          anfitriao_id: 1,
          anfitriao: pessoa(1, "Ana Souza"),
          sessoes: []
        },
        Map.new(attrs)
      )
    )
  end

  defp sessao_com(participantes), do: %Sessao{participantes: participantes}

  describe "erros/1" do
    test "traz a mensagem do campo depois de uma tentativa de gravar" do
      f = formulario(%{nome: ""}, :insert)

      assert SalaHTML.erros(f[:nome]) == "Dê um nome para a sala."
    end

    test "junta as mensagens de vários campos num texto só" do
      f = formulario(%{foco_min: 0, intervalo_min: 31, ciclos: 4}, :insert)

      assert SalaHTML.erros([f[:foco_min], f[:intervalo_min], f[:ciclos]]) ==
               "O foco deve ter de 1 a 120 minutos. O intervalo deve ter de 1 a 30 minutos."
    end

    test "fica vazio na primeira vez que o formulário abre" do
      f = formulario(%{nome: ""}, nil)

      assert SalaHTML.erros(f[:nome]) == ""
    end
  end

  test "temas/0 traz os temas do select na ordem do formulário" do
    assert hd(SalaHTML.temas()) == "Estudo em grupo"
    assert length(SalaHTML.temas()) == 6
  end

  describe "situacao/1" do
    test "sem o processo da sala aberto, a sala está no lobby" do
      assert SalaHTML.situacao(sala()) == %{classe: "sala-lobby", texto: "No lobby"}
    end

    test "sem o processo aberto, a sala que já teve sessão está concluída" do
      sala = sala(sessoes: [sessao_com([])])
      assert SalaHTML.situacao(sala) == %{classe: "sala-concluida", texto: "Concluída"}
    end

    test "acompanha a fase do processo da sala ao vivo e quem está no lobby" do
      sala = sala(sessoes: [sessao_com([])])
      # No fim, a sala "grava" sem o banco, como em sala_ao_vivo_test.exs
      gravar = fn _sala, _resultado -> {:ok, %Sessao{id: 1}} end
      pid = start_supervised!({SalaAoVivo, sala: sala, gravar: gravar})

      # Alguém abriu a sala depois da última sessão e já saiu: o processo ficou aberto
      # no lobby, sem ninguém. A sala continua concluída.
      assert SalaHTML.situacao(sala) == %{classe: "sala-concluida", texto: "Concluída"}

      # Com alguém esperando, a sala está no lobby, mesmo já tendo tido sessão
      {:ok, _ref} = Presence.entrar(sala.codigo, sala.anfitriao)
      assert SalaHTML.situacao(sala) == %{classe: "sala-lobby", texto: "No lobby"}

      # Só a anfitriã está na sala: basta ela estar pronta para começar
      :ok = SalaAoVivo.marcar_pronto(sala.codigo, sala.anfitriao_id, true)
      :ok = SalaAoVivo.comecar(sala.codigo, sala.anfitriao_id, [])
      assert SalaHTML.situacao(sala) == %{classe: "sala-ao-vivo", texto: "Em sessão"}

      # No fim da sessão, o processo grava e para
      ref = Process.monitor(pid)
      :ok = SalaAoVivo.encerrar(sala.codigo, sala.anfitriao_id)
      assert_receive {:DOWN, ^ref, :process, ^pid, :normal}
      assert SalaHTML.situacao(sala) == %{classe: "sala-concluida", texto: "Concluída"}
    end
  end

  describe "pessoas/1" do
    test "o anfitrião primeiro, depois quem estudou, em ordem alfabética e sem repetir" do
      ana = pessoa(1, "Ana Souza")
      bia = pessoa(2, "Bia Lima")
      caio = pessoa(3, "Caio Reis")

      sala = sala(anfitriao: ana, sessoes: [sessao_com([caio, ana]), sessao_com([bia, caio])])

      assert sala |> SalaHTML.pessoas() |> Enum.map(& &1.nome) ==
               ["Ana Souza", "Bia Lima", "Caio Reis"]
    end

    test "numa sala sem sessões, é só o anfitrião" do
      assert [%Usuario{nome: "Ana Souza"}] = SalaHTML.pessoas(sala())
    end
  end

  test "contagem_de_pessoas/1 usa o singular para uma pessoa" do
    assert SalaHTML.contagem_de_pessoas([pessoa(1, "Ana")]) == "1 pessoa"
    assert SalaHTML.contagem_de_pessoas([pessoa(1, "Ana"), pessoa(2, "Bia")]) == "2 pessoas"
  end

  describe "componente sala/1 (cartão da sala)" do
    test "mostra a sala, a situação e quem estuda nela, e leva à sala pelo código" do
      sala =
        sala(
          codigo: "ED5B9T",
          anfitriao: pessoa(1, "Ana Souza", "peach"),
          sessoes: [sessao_com([pessoa(2, "Bia Lima", "purple")])]
        )

      situacao = %{classe: "sala-ao-vivo", texto: "Em sessão"}
      html = SalaHTML.sala(%{sala: sala, situacao: situacao}) |> em_texto()

      assert html =~ ~s(class="room-card sala-ao-vivo")
      assert html =~ ~s(<span class="badge neutral">Em sessão</span>)
      assert html =~ ~s(class="icon-tile large purple")
      assert html =~ "<h3>Estruturas de Dados</h3>"
      assert html =~ ~s(<p class="room-subject">Computação</p>)
      assert html =~ "50 / 10 min"
      assert html =~ "1 ciclo"
      assert html =~ ~s(<span class="avatar small peach">AS</span>)
      assert html =~ ~s(<span class="avatar small purple">BL</span>)
      assert html =~ "2 pessoas"
      assert html =~ ~s(href="/salas/ED5B9T")
      assert html =~ ~s(aria-label="Abrir Estruturas de Dados")
    end

    test "mostra no máximo três avatares, mas conta todo mundo" do
      outras = for id <- 2..4, do: pessoa(id, "Pessoa #{id}")
      sala = sala(sessoes: [sessao_com(outras)])

      html =
        SalaHTML.sala(%{sala: sala, situacao: SalaHTML.situacao(sala)})
        |> em_texto()
        |> LazyHTML.from_fragment()

      assert html |> LazyHTML.query(".avatar-stack .avatar") |> Enum.count() == 3

      assert html |> LazyHTML.query(".avatar-stack > span:last-child") |> LazyHTML.text() ==
               "4 pessoas"
    end
  end
end
