defmodule NexoFoco.SessoesTest do
  use NexoFoco.DataCase, async: true

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures
  import NexoFoco.SessoesFixtures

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

  describe "buscar_sessao!/1" do
    test "traz a sessão com sala, participantes e metas" do
      sala = sala_fixture(nome: "Estruturas de Dados")
      ana = usuario_fixture(nome: "Ana")

      %{id: id} =
        sessao_fixture(sala,
          participantes: [ana.id],
          metas: [%{usuario_id: ana.id, titulo: "Revisar grafos", concluida: true}]
        )

      sessao = Sessoes.buscar_sessao!(id)

      assert sessao.sala.nome == "Estruturas de Dados"
      assert [%{nome: "Ana"}] = sessao.participantes
      assert [%{titulo: "Revisar grafos", usuario: %{nome: "Ana"}}] = sessao.metas
    end

    test "levanta Ecto.NoResultsError para id inexistente" do
      assert_raise Ecto.NoResultsError, fn -> Sessoes.buscar_sessao!(-1) end
    end
  end
end
