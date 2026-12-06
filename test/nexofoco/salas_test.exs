defmodule NexoFoco.SalasTest do
  use NexoFoco.DataCase, async: true

  import NexoFoco.ContasFixtures
  import NexoFoco.SalasFixtures
  import NexoFoco.SessoesFixtures

  alias NexoFoco.Salas
  alias NexoFoco.Salas.Sala

  describe "criar_sala/2" do
    test "cria a sala com o anfitrião e um código de convite" do
      anfitriao = usuario_fixture()

      assert {:ok, %Sala{} = sala} = Salas.criar_sala(anfitriao, atributos_de_sala())
      assert sala.anfitriao_id == anfitriao.id
      assert sala.nome == "Revisão de Cálculo II"
      assert sala.codigo =~ ~r/^[A-HJ-NP-Z2-9]{6}$/
    end

    test "não aceita código nem anfitrião vindos dos atributos" do
      anfitriao = usuario_fixture()
      outro = usuario_fixture()

      {:ok, sala} =
        Salas.criar_sala(anfitriao, atributos_de_sala(codigo: "AAAAAA", anfitriao_id: outro.id))

      assert sala.codigo != "AAAAAA"
      assert sala.anfitriao_id == anfitriao.id
    end

    test "cada sala ganha um código diferente" do
      codigos = for _ <- 1..20, do: sala_fixture().codigo

      assert length(Enum.uniq(codigos)) == 20
    end

    test "valida os campos com os limites do formulário" do
      anfitriao = usuario_fixture()

      assert {:error, changeset} =
               Salas.criar_sala(anfitriao, %{
                 nome: "",
                 tema: "Astrologia",
                 foco_min: 0,
                 intervalo_min: 31,
                 ciclos: 9
               })

      assert errors_on(changeset) == %{
               nome: ["Dê um nome para a sala."],
               tema: ["Escolha um dos temas da lista."],
               foco_min: ["O foco deve ter de 1 a 120 minutos."],
               intervalo_min: ["O intervalo deve ter de 1 a 30 minutos."],
               ciclos: ["A sala tem de 1 a 8 ciclos."]
             }
    end

    test "nome longo demais ou tempos em branco também voltam com erro" do
      anfitriao = usuario_fixture()

      assert {:error, changeset} =
               Salas.criar_sala(
                 anfitriao,
                 atributos_de_sala(
                   nome: String.duplicate("a", 71),
                   foco_min: "",
                   intervalo_min: ""
                 )
               )

      assert errors_on(changeset) == %{
               nome: ["Use no máximo 70 caracteres."],
               foco_min: ["Informe o tempo de foco."],
               intervalo_min: ["Informe o tempo de intervalo."]
             }
    end
  end

  describe "buscar_por_codigo/1" do
    test "acha a sala ignorando maiúsculas e espaços" do
      sala = sala_fixture(codigo: "NX4K7Q")

      assert Salas.buscar_por_codigo("NX4K7Q").id == sala.id
      assert Salas.buscar_por_codigo(" nx4k 7q ").id == sala.id
    end

    test "carrega o anfitrião" do
      anfitriao = usuario_fixture(nome: "Lucas Góes")
      sala_fixture(anfitriao: anfitriao, codigo: "NX4K7Q")

      assert Salas.buscar_por_codigo("NX4K7Q").anfitriao.nome == "Lucas Góes"
    end

    test "devolve nil para código inexistente ou que não é texto" do
      assert Salas.buscar_por_codigo("ZZZZZZ") == nil
      assert Salas.buscar_por_codigo(nil) == nil
    end
  end

  describe "listar_salas/1" do
    test "lista as salas que a pessoa criou e as em que estudou" do
      pessoa = usuario_fixture()
      criada = sala_fixture(anfitriao: pessoa)
      estudou = sala_fixture()
      _de_outros = sala_fixture()
      sessao_fixture(estudou, participantes: [pessoa.id])

      ids = pessoa |> Salas.listar_salas() |> Enum.map(& &1.id) |> Enum.sort()

      assert ids == Enum.sort([criada.id, estudou.id])
    end

    test "não repete a sala quando há várias sessões nela" do
      pessoa = usuario_fixture()
      sala = sala_fixture(anfitriao: pessoa)
      sessao_fixture(sala, participantes: [pessoa.id])
      sessao_fixture(sala, participantes: [pessoa.id])

      assert [%Sala{}] = Salas.listar_salas(pessoa)
    end

    test "traz o anfitrião e quem estudou em cada sessão" do
      pessoa = usuario_fixture()
      colega = usuario_fixture()
      sala = sala_fixture(anfitriao: pessoa)
      sessao_fixture(sala, participantes: [pessoa.id, colega.id])

      assert [%Sala{anfitriao: anfitriao, sessoes: [sessao]}] = Salas.listar_salas(pessoa)
      assert anfitriao.id == pessoa.id
      assert sessao.participantes |> Enum.map(& &1.id) |> Enum.sort() == [pessoa.id, colega.id]
    end

    test "é vazia para quem não tem salas" do
      assert Salas.listar_salas(usuario_fixture()) == []
    end
  end
end
