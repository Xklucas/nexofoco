defmodule NexoFocoWeb.ConfiguracaoControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures

  alias NexoFoco.Contas

  setup %{conn: conn} do
    usuario = usuario_fixture(nome: "Ana Souza", cor: "purple")
    %{conn: init_test_session(conn, usuario_autenticado_id: usuario.id), usuario: usuario}
  end

  describe "GET /configuracoes" do
    test "mostra o formulário com os dados da conta", %{conn: conn, usuario: usuario} do
      html = conn |> get(~p"/configuracoes") |> html_response(200)
      pagina = LazyHTML.from_document(html)

      assert html =~ ~s(id="form-perfil")
      assert html =~ ~s(class="nav-item active" href="/configuracoes")
      assert LazyHTML.attribute(LazyHTML.query(pagina, "#nome-perfil"), "value") == [usuario.nome]

      assert LazyHTML.attribute(
               LazyHTML.query(pagina, ~s(input[type="email"][disabled])),
               "value"
             ) ==
               [usuario.email]

      assert LazyHTML.attribute(LazyHTML.query(pagina, ~s(input[type="radio"][checked])), "value") ==
               [usuario.cor]
    end
  end

  describe "PUT /configuracoes" do
    test "salva o perfil da sessão e atualiza a barra lateral", %{usuario: usuario} do
      outra_pessoa = usuario_fixture()

      conn =
        build_conn()
        |> post(~p"/acesso", %{"email" => usuario.email, "senha" => "12345678"})
        |> get(~p"/configuracoes")

      form =
        conn |> html_response(200) |> LazyHTML.from_document() |> LazyHTML.query("#form-perfil")

      assert LazyHTML.attribute(form, "action") == [~p"/configuracoes"]

      assert LazyHTML.attribute(LazyHTML.query(form, ~s(input[name="_method"])), "value") == [
               "put"
             ]

      [token] = LazyHTML.attribute(LazyHTML.query(form, ~s(input[name="_csrf_token"])), "value")

      conn =
        conn
        |> recycle()
        |> put_private(:plug_skip_csrf_protection, false)
        |> post(~p"/configuracoes", %{
          "_method" => "put",
          "_csrf_token" => token,
          "perfil" => %{
            "nome" => "  Ana Lima  ",
            "cor" => "blue",
            "id" => outra_pessoa.id,
            "email" => outra_pessoa.email
          }
        })

      assert conn.method == "PUT"
      assert redirected_to(conn, 303) == ~p"/configuracoes"
      assert %{nome: "Ana Lima", cor: "blue", email: email} = Contas.buscar_usuario(usuario.id)
      assert email == usuario.email
      assert Contas.buscar_usuario(outra_pessoa.id) == outra_pessoa

      pagina = conn |> get(~p"/configuracoes") |> html_response(200) |> LazyHTML.from_document()

      assert pagina |> LazyHTML.query(".sidebar-profile strong") |> LazyHTML.text() == "Ana Lima"
      assert pagina |> LazyHTML.query(".sidebar-profile .avatar.blue") |> LazyHTML.text() == "AL"

      assert pagina |> LazyHTML.query("#flash-info.notice p") |> LazyHTML.text() ==
               "Perfil atualizado!"
    end

    test "mostra os erros nos campos sem gravar o perfil inválido", ctx do
      pagina =
        ctx.conn
        |> put(~p"/configuracoes", %{"perfil" => %{"nome" => "A", "cor" => "vermelho"}})
        |> html_response(422)
        |> LazyHTML.from_document()

      assert pagina |> LazyHTML.query("#erro-perfil") |> LazyHTML.text() =~
               "Use um nome de 2 a 60 caracteres."

      assert pagina |> LazyHTML.query("#erro-cor") |> LazyHTML.text() =~ "Escolha uma cor válida."
      assert LazyHTML.attribute(LazyHTML.query(pagina, "#nome-perfil"), "value") == ["A"]
      assert Contas.buscar_usuario(ctx.usuario.id) == ctx.usuario
    end

    test "exige login para atualizar o perfil", %{usuario: usuario} do
      conn =
        put(build_conn(), ~p"/configuracoes", %{
          "perfil" => %{"nome" => "Outro nome", "cor" => "blue"}
        })

      assert redirected_to(conn) == ~p"/"
      assert Contas.buscar_usuario(usuario.id) == usuario
    end
  end
end
