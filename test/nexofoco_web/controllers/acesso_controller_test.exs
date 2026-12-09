defmodule NexoFocoWeb.AcessoControllerTest do
  use NexoFocoWeb.ConnCase

  import NexoFoco.ContasFixtures

  alias NexoFoco.Contas

  describe "GET /" do
    test "mostra a tela de acesso com o título padrão", %{conn: conn} do
      html = conn |> get(~p"/") |> html_response(200)

      assert html =~ ~s(id="form-acesso")
      assert html =~ ~s(action="/acesso")
      assert html =~ ~s(name="_csrf_token")
      assert html =~ "NexoFoco · Seu ritmo, em boa companhia"
    end

    test "não usa a casca das páginas internas", %{conn: conn} do
      html = conn |> get(~p"/") |> html_response(200)

      refute html =~ ~s(id="sidebar")
    end

    test "quem já está logado vai direto para o dashboard", %{conn: conn} do
      usuario = usuario_fixture()
      conn = init_test_session(conn, usuario_autenticado_id: usuario.id)

      assert conn |> get(~p"/") |> redirected_to() == ~p"/dashboard"
      assert conn |> get(~p"/?modo=criar") |> redirected_to() == ~p"/dashboard"
    end

    test "mostra o formulário de cadastro com CSRF na aba Criar conta", %{conn: conn} do
      html = conn |> get(~p"/?modo=criar") |> html_response(200)

      assert html =~ ~s(action="/cadastro")
      assert html =~ ~s(name="_csrf_token")
      assert html =~ ~s(id="campo-nome")
    end
  end

  describe "POST /cadastro" do
    test "cria a conta e abre o dashboard com a sessão", %{conn: conn} do
      email = email_unico()
      conn = get(conn, ~p"/?modo=criar")

      [_, token] =
        Regex.run(~r/name="_csrf_token"[^>]*value="([^"]+)"/, html_response(conn, 200))

      conn =
        conn
        |> recycle()
        |> put_private(:plug_skip_csrf_protection, false)
        |> post(~p"/cadastro", %{
          "nome" => "Ana",
          "email" => email,
          "senha" => "senha123",
          "_csrf_token" => token
        })

      assert redirected_to(conn) == ~p"/dashboard"
      assert Contas.buscar_usuario(get_session(conn, :usuario_autenticado_id)).email == email

      aviso =
        conn
        |> get(~p"/dashboard")
        |> html_response(200)
        |> LazyHTML.from_document()
        |> LazyHTML.query("#flash-group #flash-info.notice[role=status] p")

      assert LazyHTML.text(aviso) == "Conta criada com sucesso."
    end

    test "mostra o erro do e-mail repetido na aba de cadastro", %{conn: conn} do
      usuario = usuario_fixture()

      html =
        conn
        |> post(~p"/cadastro", %{"nome" => "Ana", "email" => usuario.email, "senha" => "senha123"})
        |> html_response(422)

      assert html =~ ~s(action="/cadastro")
      assert html =~ ~r/id="erro-email"[^>]*>\s*Este e-mail já está cadastrado\./
      assert html =~ ~s(value="#{usuario.email}")
      refute html =~ "senha123"
    end
  end

  describe "POST /acesso" do
    test "troca a sessão anterior pela do usuário após o login", %{conn: conn} do
      anterior = usuario_fixture()
      usuario = usuario_fixture()

      conn =
        conn
        |> init_test_session(usuario_autenticado_id: anterior.id, temporario: "valor antigo")
        |> post(~p"/acesso", %{"email" => usuario.email, "senha" => "12345678"})

      assert redirected_to(conn) == ~p"/dashboard"
      assert get_session(conn, :usuario_autenticado_id) == usuario.id
      assert get_session(conn, :temporario) == nil

      html = conn |> get(~p"/dashboard") |> html_response(200)
      assert html =~ "Login realizado com sucesso."
    end

    test "a sessão continua depois de fechar o navegador, por 30 dias", %{conn: conn} do
      usuario = usuario_fixture()
      conn = post(conn, ~p"/acesso", %{"email" => usuario.email, "senha" => "12345678"})

      # Com max_age, o navegador guarda o cookie em disco em vez de apagá-lo ao fechar
      assert conn.resp_cookies["_nexofoco_key"].max_age == 30 * 24 * 60 * 60
    end

    test "mostra o erro de senha inválida sem iniciar sessão", %{conn: conn} do
      usuario = usuario_fixture()
      conn = post(conn, ~p"/acesso", %{"email" => usuario.email, "senha" => "senha-errada"})
      html = html_response(conn, 422)

      assert html =~ ~s(action="/acesso")
      assert html =~ ~r/id="erro-senha"[^>]*>\s*E-mail ou senha inválidos\./
      refute html =~ "senha-errada"
      assert get_session(conn, :usuario_autenticado_id) == nil
    end
  end

  describe "DELETE /acesso" do
    test "o botão Sair encerra a sessão e o dashboard volta a exigir login", %{conn: conn} do
      usuario = usuario_fixture()

      conn =
        conn
        |> post(~p"/acesso", %{"email" => usuario.email, "senha" => "12345678"})
        |> get(~p"/dashboard")

      form =
        conn |> html_response(200) |> LazyHTML.from_document() |> LazyHTML.query("#form-sair")

      assert LazyHTML.attribute(form, "action") == [~p"/acesso"]

      assert LazyHTML.attribute(LazyHTML.query(form, ~s(input[name="_method"])), "value") == [
               "delete"
             ]

      [token] = LazyHTML.attribute(LazyHTML.query(form, ~s(input[name="_csrf_token"])), "value")

      conn =
        conn
        |> recycle()
        |> put_private(:plug_skip_csrf_protection, false)
        |> post(~p"/acesso", %{"_method" => "delete", "_csrf_token" => token})

      assert conn.method == "DELETE"
      assert redirected_to(conn, 303) == ~p"/"
      assert get_session(conn, :usuario_autenticado_id) == nil
      # O cookie de 30 dias é apagado na hora (max_age 0)
      assert conn.resp_cookies["_nexofoco_key"].max_age == 0
      assert conn |> get(~p"/dashboard") |> redirected_to() == ~p"/"
    end
  end
end
