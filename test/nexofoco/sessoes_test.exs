defmodule NexoFoco.SessoesTest do
  use NexoFoco.DataCase, async: true

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures
  import NexoFoco.SessoesFixtures

  alias NexoFoco.Salas.Sala
  alias NexoFoco.Sessoes
  alias NexoFoco.Sessoes.{Meta, Participacao, Sessao}

  describe "registrar_sessao/2" do
    test "grava a sessão com participantes e metas" do
      sala = sala_fixture(ciclos: 4)
      ana = usuario_fixture(nome: "Ana")
      bia = usuario_fixture(nome: "Bia")

      resultado =
        resultado_de_sessao(
          participantes: [ana.id, bia.id],
          metas: [
            %{usuario_id: ana.id, titulo: "Resolver exercícios", concluida: true},
            %{usuario_id: bia.id, titulo: "Ler o capítulo 3", concluida: false}
          ]
        )

      assert {:ok, %Sessao{} = sessao} = Sessoes.registrar_sessao(sala, resultado)
      assert sessao.sala_id == sala.id
      assert sessao.motivo == "concluida"
      assert sessao.ciclos_planejados == 4
      assert sessao.foco_segundos == 6000
      assert sessao.participantes |> Enum.map(& &1.nome) |> Enum.sort() == ["Ana", "Bia"]

      assert [%Meta{titulo: "Resolver exercícios", concluida: true}] =
               Enum.filter(sessao.metas, &(&1.usuario.id == ana.id))
    end

    test "conta cada participante uma vez só" do
      sala = sala_fixture()
      ana = usuario_fixture()

      sessao = sessao_fixture(sala, participantes: [ana.id, ana.id])

      assert length(sessao.participantes) == 1
    end

    test "recusa motivo desconhecido e não grava nada" do
      sala = sala_fixture()
      ana = usuario_fixture()

      assert {:error, changeset} =
               Sessoes.registrar_sessao(
                 sala,
                 resultado_de_sessao(motivo: "abandonada", participantes: [ana.id])
               )

      assert "is invalid" in errors_on(changeset).motivo
      assert Repo.aggregate(Sessao, :count) == 0
    end

    test "recusa fim antes do início" do
      inicio = ~U[2026-12-01 18:00:00Z]

      assert {:error, changeset} =
               Sessoes.registrar_sessao(
                 sala_fixture(),
                 resultado_de_sessao(
                   iniciada_em: inicio,
                   encerrada_em: DateTime.add(inicio, -1, :minute)
                 )
               )

      assert "não pode ser antes do início" in errors_on(changeset).encerrada_em
    end

    test "desfaz tudo se uma meta for inválida" do
      sala = sala_fixture()
      ana = usuario_fixture()

      assert {:error, changeset} =
               Sessoes.registrar_sessao(
                 sala,
                 resultado_de_sessao(
                   participantes: [ana.id],
                   metas: [%{usuario_id: ana.id, titulo: "", concluida: false}]
                 )
               )

      assert "can't be blank" in errors_on(changeset).titulo
      assert Repo.aggregate(Sessao, :count) == 0
      assert Repo.aggregate(Participacao, :count) == 0
    end
  end

  describe "listar_sessoes/1" do
    test "lista só as sessões da pessoa, da mais recente para a mais antiga" do
      sala = sala_fixture()
      ana = usuario_fixture()
      outra = usuario_fixture()

      antiga =
        sessao_fixture(sala,
          participantes: [ana.id],
          iniciada_em: ~U[2026-11-20 18:00:00Z],
          encerrada_em: ~U[2026-11-20 19:00:00Z]
        )

      recente =
        sessao_fixture(sala,
          participantes: [ana.id],
          iniciada_em: ~U[2026-11-28 18:00:00Z],
          encerrada_em: ~U[2026-11-28 19:00:00Z]
        )

      _de_outra = sessao_fixture(sala, participantes: [outra.id])

      sessoes = Sessoes.listar_sessoes(ana)

      assert Enum.map(sessoes, & &1.id) == [recente.id, antiga.id]
      assert hd(sessoes).sala.id == sala.id
    end
  end

  describe "buscar_sessao!/2" do
    test "traz a sessão com sala, participantes e metas" do
      sala = sala_fixture(nome: "Estruturas de Dados")
      ana = usuario_fixture(nome: "Ana")

      %{id: id} =
        sessao_fixture(sala,
          participantes: [ana.id],
          metas: [%{usuario_id: ana.id, titulo: "Revisar grafos", concluida: true}]
        )

      sessao = Sessoes.buscar_sessao!(ana, id)

      assert sessao.sala.nome == "Estruturas de Dados"
      assert [%{nome: "Ana"}] = sessao.participantes
      assert [%{titulo: "Revisar grafos", usuario: %{nome: "Ana"}}] = sessao.metas
    end

    test "levanta Ecto.NoResultsError para id inexistente" do
      ana = usuario_fixture()
      assert_raise Ecto.NoResultsError, fn -> Sessoes.buscar_sessao!(ana, -1) end
    end

    test "levanta Ecto.NoResultsError para quem não participou da sessão" do
      ana = usuario_fixture()
      caio = usuario_fixture()
      %{id: id} = sessao_fixture(sala_fixture(), participantes: [ana.id])

      assert_raise Ecto.NoResultsError, fn -> Sessoes.buscar_sessao!(caio, id) end
    end
  end

  # ---- Estatísticas ----

  # Uma sessão de `foco` segundos de `pessoa`, começando em `inicio`
  defp sessao_com_foco(sala, pessoa, inicio, foco) do
    sessao_fixture(sala,
      participantes: [pessoa.id],
      iniciada_em: inicio,
      encerrada_em: DateTime.add(inicio, foco),
      foco_segundos: foco
    )
  end

  # O instante `hora` de `dias_atras` dias atrás, em UTC
  defp dias_atras(dias_atras, hora) do
    DateTime.new!(Date.add(Date.utc_today(), -dias_atras), hora, "Etc/UTC")
  end

  describe "totais/1" do
    test "conta as sessões da pessoa e soma o foco delas" do
      sala = sala_fixture()
      ana = usuario_fixture()
      outra = usuario_fixture()

      sessao_com_foco(sala, ana, ~U[2026-11-20 18:00:00Z], 6000)
      sessao_com_foco(sala, ana, ~U[2026-11-28 18:00:00Z], 1500)
      sessao_com_foco(sala, outra, ~U[2026-11-28 18:00:00Z], 3000)

      assert Sessoes.totais(ana) == %{sessoes: 2, foco_segundos: 7500}
    end

    test "sem sessões, tudo zero" do
      assert Sessoes.totais(usuario_fixture()) == %{sessoes: 0, foco_segundos: 0}
    end
  end

  describe "contar_metas/1" do
    test "conta só as metas da pessoa, e quantas ela concluiu" do
      ana = usuario_fixture()
      bia = usuario_fixture()

      sessao_fixture(sala_fixture(),
        participantes: [ana.id, bia.id],
        metas: [
          %{usuario_id: ana.id, titulo: "Resolver exercícios", concluida: true},
          %{usuario_id: ana.id, titulo: "Revisar o conteúdo", concluida: false},
          %{usuario_id: bia.id, titulo: "Ler o capítulo 3", concluida: true}
        ]
      )

      sessao_fixture(sala_fixture(),
        participantes: [ana.id],
        metas: [%{usuario_id: ana.id, titulo: "Fazer um resumo", concluida: true}]
      )

      assert Sessoes.contar_metas(ana) == %{concluidas: 2, total: 3}
    end

    test "sem metas, tudo zero" do
      assert Sessoes.contar_metas(usuario_fixture()) == %{concluidas: 0, total: 0}
    end
  end

  describe "foco_por_dia/1" do
    test "soma o foco de cada um dos últimos 7 dias, com 0 nos dias sem sessão" do
      sala = sala_fixture()
      ana = usuario_fixture()
      hoje = Date.utc_today()

      sessao_com_foco(sala, ana, dias_atras(0, ~T[00:00:00]), 1500)
      sessao_com_foco(sala, ana, dias_atras(0, ~T[00:30:00]), 600)
      sessao_com_foco(sala, ana, dias_atras(2, ~T[23:59:00]), 3000)
      # O primeiro dia do gráfico começa à meia-noite
      sessao_com_foco(sala, ana, dias_atras(6, ~T[00:00:00]), 4500)
      # 7 dias atrás já fica fora, mesmo mais tarde que a hora de agora
      sessao_com_foco(sala, ana, dias_atras(7, ~T[23:59:59]), 9000)
      sessao_com_foco(sala, usuario_fixture(), dias_atras(0, ~T[00:00:00]), 9000)

      assert Sessoes.foco_por_dia(ana) == [
               {Date.add(hoje, -6), 4500},
               {Date.add(hoje, -5), 0},
               {Date.add(hoje, -4), 0},
               {Date.add(hoje, -3), 0},
               {Date.add(hoje, -2), 3000},
               {Date.add(hoje, -1), 0},
               {hoje, 2100}
             ]
    end

    test "sem sessões, os 7 dias com 0" do
      dias = Sessoes.foco_por_dia(usuario_fixture())

      assert length(dias) == 7
      assert Enum.all?(dias, fn {_dia, segundos} -> segundos == 0 end)
      assert {Date.utc_today(), 0} == List.last(dias)
    end
  end

  describe "foco_por_tema/1" do
    test "soma o foco das salas de cada tema, do maior para o menor" do
      ana = usuario_fixture()
      calculo = sala_fixture(tema: "Matemática")
      algebra = sala_fixture(tema: "Matemática")
      estruturas = sala_fixture(tema: "Computação")

      sessao_com_foco(calculo, ana, ~U[2026-11-20 18:00:00Z], 1500)
      sessao_com_foco(algebra, ana, ~U[2026-11-21 18:00:00Z], 3000)
      sessao_com_foco(estruturas, ana, ~U[2026-11-22 18:00:00Z], 9000)
      sessao_com_foco(estruturas, usuario_fixture(), ~U[2026-11-22 18:00:00Z], 9000)

      assert Sessoes.foco_por_tema(ana) == [{"Computação", 9000}, {"Matemática", 4500}]
    end

    test "sem sessões, lista vazia" do
      assert Sessoes.foco_por_tema(usuario_fixture()) == []
    end
  end

  describe "foco_por_sala/1" do
    test "soma o foco e conta as sessões de cada sala, do maior foco para o menor" do
      ana = usuario_fixture()
      calculo = sala_fixture(nome: "Revisão de Cálculo II")
      estruturas = sala_fixture(nome: "Estruturas de Dados")

      sessao_com_foco(calculo, ana, ~U[2026-11-20 18:00:00Z], 6000)
      sessao_com_foco(estruturas, ana, ~U[2026-11-21 18:00:00Z], 3000)
      sessao_com_foco(estruturas, ana, ~U[2026-11-22 18:00:00Z], 9000)
      sessao_com_foco(calculo, usuario_fixture(), ~U[2026-11-22 18:00:00Z], 9000)

      assert [
               {%Sala{nome: "Estruturas de Dados"}, 12000, 2},
               {%Sala{nome: "Revisão de Cálculo II"}, 6000, 1}
             ] = Sessoes.foco_por_sala(ana)
    end

    test "sem sessões, lista vazia" do
      assert Sessoes.foco_por_sala(usuario_fixture()) == []
    end
  end
end
