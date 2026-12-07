defmodule NexoFocoWeb.SessaoHTMLTest do
  use ExUnit.Case, async: true

  alias NexoFoco.Contas.Usuario
  alias NexoFoco.Salas.Sala
  alias NexoFoco.Sessoes.{Meta, Sessao}
  alias NexoFocoWeb.SessaoHTML

  # Os templates são funções do módulo HTML: chamamos direto e convertemos o resultado
  # em texto, como no IEx (Unidade 4.2, "Inspecionando a Renderização de Templates").
  defp em_texto(renderizado) do
    renderizado
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  describe "formatar_duracao/1" do
    test "segundos, minutos e horas, como o formatarDuracao do comum.js" do
      assert SessaoHTML.formatar_duracao(40) == "40 s"
      assert SessaoHTML.formatar_duracao(1500) == "25 min"
      assert SessaoHTML.formatar_duracao(6000) == "1h 40min"
      assert SessaoHTML.formatar_duracao(7500) == "2h 05min"
    end
  end

  describe "datas" do
    test "dia com dois dígitos e mês abreviado" do
      assert SessaoHTML.dia(~U[2026-10-05 15:30:00Z]) == "05"
      assert SessaoHTML.mes_abreviado(~U[2026-10-05 15:30:00Z]) == "out"
      assert SessaoHTML.mes_abreviado(~U[2026-03-05 15:30:00Z]) == "mar"
    end

    test "data por extenso" do
      assert SessaoHTML.data_por_extenso(~U[2026-10-10 09:05:00Z]) == "10 de outubro às 09:05"
    end

    test "classes de período para o filtro do historico.js" do
      agora = DateTime.utc_now()

      assert SessaoHTML.classes_de_periodo(agora) == "ultimos-30 ultimos-7"
      assert SessaoHTML.classes_de_periodo(DateTime.add(agora, -10, :day)) == "ultimos-30"
      assert SessaoHTML.classes_de_periodo(DateTime.add(agora, -40, :day)) == ""
    end

    test "o período conta dias do calendário, como o gráfico das estatísticas" do
      hoje = Date.utc_today()
      as = fn dias_atras, hora -> DateTime.new!(Date.add(hoje, -dias_atras), hora, "Etc/UTC") end

      assert SessaoHTML.classes_de_periodo(as.(6, ~T[00:00:00])) == "ultimos-30 ultimos-7"
      # 7 dias atrás já fica fora, mesmo mais tarde que a hora de agora
      assert SessaoHTML.classes_de_periodo(as.(7, ~T[23:59:59])) == "ultimos-30"
      assert SessaoHTML.classes_de_periodo(as.(29, ~T[00:00:00])) == "ultimos-30"
      assert SessaoHTML.classes_de_periodo(as.(30, ~T[23:59:59])) == ""
    end
  end

  describe "textos" do
    test "singular e plural" do
      assert SessaoHTML.ciclos(1) == "1 ciclo"
      assert SessaoHTML.ciclos(4) == "4 ciclos"
      assert SessaoHTML.contagem_de_sessoes([%Sessao{}]) == "1 sessão"
      assert SessaoHTML.contagem_de_sessoes([]) == "0 sessões"
    end

    test "motivo da sessão" do
      assert SessaoHTML.motivo("concluida") == "Sessão concluída"
      assert SessaoHTML.motivo("encerrada") == "Sessão encerrada pelo anfitrião"
    end

    test "iniciais do nome" do
      assert SessaoHTML.iniciais("Lucas Góes") == "LG"
      assert SessaoHTML.iniciais("Otávio Silva Bitencourt") == "OB"
      assert SessaoHTML.iniciais("ana") == "A"
    end
  end

  describe "metas" do
    test "contagem de feitas sobre o total, só das metas da pessoa" do
      metas = [
        %Meta{usuario_id: 1, concluida: true},
        %Meta{usuario_id: 1, concluida: false},
        %Meta{usuario_id: 2, concluida: true}
      ]

      assert metas |> SessaoHTML.metas_de(%Usuario{id: 1}) |> SessaoHTML.contagem_de_metas() ==
               "1/2"

      assert SessaoHTML.contagem_de_metas([]) == "0/0"
    end

    test "metas_por_participante/1 junta cada pessoa às suas metas, em ordem alfabética" do
      bia = %Usuario{id: 2, nome: "Bia"}
      ana = %Usuario{id: 1, nome: "Ana"}
      meta_da_bia = %Meta{usuario_id: 2, titulo: "Ler"}

      sessao = %Sessao{participantes: [bia, ana], metas: [meta_da_bia]}

      assert SessaoHTML.metas_por_participante(sessao) == [{ana, []}, {bia, [meta_da_bia]}]
    end
  end

  describe "componente sessao/1 (linha do histórico)" do
    test "mostra a sessão e leva ao resumo" do
      sessao = %Sessao{
        id: 7,
        iniciada_em: ~U[2026-10-10 15:30:00Z],
        foco_segundos: 6000,
        ciclos_concluidos: 4,
        sala: %Sala{nome: "Revisão de Cálculo II"},
        metas: [
          %Meta{usuario_id: 1, concluida: true},
          %Meta{usuario_id: 1, concluida: false},
          %Meta{usuario_id: 2, concluida: true}
        ]
      }

      html = SessaoHTML.sessao(%{sessao: sessao, usuario: %Usuario{id: 1}}) |> em_texto()

      assert html =~ ~s(href="/historico/7")
      assert html =~ "<strong>10</strong>"
      assert html =~ "<small>out</small>"
      assert html =~ "Revisão de Cálculo II"
      assert html =~ "1h 40min de foco"
      assert html =~ "4 ciclos"
      assert html =~ "1/2 metas"
    end
  end

  describe "componente meta/1" do
    test "meta feita tem o check verde" do
      html =
        SessaoHTML.meta(%{meta: %Meta{titulo: "Resolver a lista", concluida: true}}) |> em_texto()

      assert html =~ ~s(class="finished-goal")
      assert html =~ "Resolver a lista"
    end

    test "meta pendente não tem" do
      html =
        SessaoHTML.meta(%{meta: %Meta{titulo: "Ler o capítulo 3", concluida: false}})
        |> em_texto()

      refute html =~ "finished-goal"
      assert html =~ "Ler o capítulo 3"
    end
  end
end
