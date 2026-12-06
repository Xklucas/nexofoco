defmodule NexoFoco.ContasTest do
  use NexoFoco.DataCase, async: true

  import NexoFoco.ContasFixtures

  alias NexoFoco.Contas

  describe "cadastrar_usuario/1" do
    test "normaliza o e-mail e guarda o hash da senha" do
      assert {:ok, usuario} =
               Contas.cadastrar_usuario(%{
                 nome: "  Ana Silva  ",
                 email: "  ANA@nexofoco.test  ",
                 senha: "senha123"
               })

      assert usuario.nome == "Ana Silva"
      assert usuario.email == "ana@nexofoco.test"
      assert usuario.senha == nil
      assert usuario.senha_hash != "senha123"
      assert Pbkdf2.verify_pass("senha123", Contas.buscar_usuario(usuario.id).senha_hash)
    end

    test "rejeita nome em branco, e-mail inválido e senha curta" do
      assert {:error, changeset} =
               Contas.cadastrar_usuario(%{nome: " ", email: "ana@", senha: "1234567"})

      assert errors_on(changeset) == %{
               nome: ["Informe o seu nome."],
               email: ["Informe um e-mail válido."],
               senha: ["A senha deve ter pelo menos 8 caracteres."]
             }
    end

    test "rejeita cadastro com e-mail que já existe" do
      usuario = usuario_fixture()

      assert {:error, changeset} =
               Contas.cadastrar_usuario(%{
                 nome: "Outra pessoa",
                 email: String.upcase(usuario.email),
                 senha: "senha123"
               })

      assert errors_on(changeset).email == ["Este e-mail já está cadastrado."]
    end
  end

  describe "autenticar_usuario/2" do
    test "autentica uma conta existente com a senha correta" do
      usuario = usuario_fixture()

      assert Contas.autenticar_usuario(" #{String.upcase(usuario.email)} ", "12345678").id ==
               usuario.id
    end

    test "devolve nil quando as credenciais não conferem" do
      usuario = usuario_fixture()

      assert Contas.autenticar_usuario(usuario.email, "senha errada") == nil
      assert Contas.autenticar_usuario(email_unico(), "12345678") == nil
    end
  end

  describe "buscar_usuario/1" do
    test "acha o usuário pelo id" do
      usuario = usuario_fixture()

      assert Contas.buscar_usuario(usuario.id).id == usuario.id
    end

    test "devolve nil para id inexistente ou nil" do
      assert Contas.buscar_usuario(-1) == nil
      assert Contas.buscar_usuario(nil) == nil
    end
  end

  describe "usuario_demonstracao/0" do
    test "é o primeiro usuário criado" do
      primeiro = usuario_fixture()
      _segundo = usuario_fixture()

      assert Contas.usuario_demonstracao().id == primeiro.id
    end

    test "é nil com o banco vazio" do
      assert Contas.usuario_demonstracao() == nil
    end
  end
end
