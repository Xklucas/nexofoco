defmodule NexoFocoWeb.ErrorHTMLTest do
  use NexoFocoWeb.ConnCase, async: true

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template, only: [render_to_string: 4]

  defp pagina(codigo) do
    NexoFocoWeb.ErrorHTML
    |> render_to_string(codigo, "html", [])
    |> LazyHTML.from_document()
  end

  defp texto(pagina, seletor), do: pagina |> LazyHTML.query(seletor) |> LazyHTML.text()

  test "404 é uma página completa, com o estilo do site e o caminho de volta" do
    pagina = pagina("404")

    assert texto(pagina, "title") == "NexoFoco · Página não encontrada"
    assert texto(pagina, "#pagina-erro h3") == "Página não encontrada"

    assert pagina |> LazyHTML.query("link[rel=stylesheet]") |> LazyHTML.attribute("href") == [
             "/css/style.css"
           ]

    assert pagina |> LazyHTML.query(~s(#pagina-erro a[href="/dashboard"])) |> Enum.count() == 1
  end

  test "cada código de erro tem o seu título" do
    for {codigo, titulo} <- [
          {"400", "Pedido inválido"},
          {"403", "Acesso negado"},
          {"500", "Algo deu errado"},
          # Os outros usam o nome do código, do Phoenix
          {"405", "Method Not Allowed"}
        ] do
      assert texto(pagina(codigo), "#pagina-erro h3") == titulo
    end
  end

  test "um endereço que não existe mostra a página de erro", %{conn: conn} do
    assert conn |> get("/pagina-que-nao-existe") |> html_response(404) =~ "Página não encontrada"
  end
end
