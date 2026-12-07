defmodule NexoFocoWeb.ErrorHTML do
  @moduledoc """
  As páginas de erro das requisições HTML, chamadas pelo endpoint (veja
  `render_errors` em `config/config.exs`).

  Uma página só, `error_html/erro.html.heex`, com o título e o texto conforme o
  código do erro. Ela é um documento completo, porque o endpoint mostra os erros
  sem layout (`layout: false`): assim, a página não depende de nada que possa ter
  falhado, como a pessoa logada.

  Em desenvolvimento, `debug_errors: true` mostra a página de depuração do Phoenix
  no lugar desta. Para ver esta página, rode os testes ou o servidor em produção.
  """
  use NexoFocoWeb, :html

  embed_templates "error_html/*"

  # O Phoenix chama render("404.html", assigns), render("500.html", assigns)...
  def render(template, _assigns) do
    {titulo, texto} = textos(template)
    erro(%{titulo: titulo, texto: texto})
  end

  defp textos("400.html"),
    do:
      {"Pedido inválido",
       "O endereço tem algo que o servidor não entendeu. Confira e tente de novo."}

  # Um formulário enviado depois de a sessão de login mudar (o token CSRF não confere)
  defp textos("403.html"),
    do: {"Acesso negado", "Recarregue a página e tente de novo."}

  defp textos("404.html"),
    do:
      {"Página não encontrada", "O endereço pode estar errado, ou a página não está disponível."}

  defp textos("500.html"),
    do: {"Algo deu errado", "O erro foi do nosso lado. Tente de novo em instantes."}

  defp textos(template),
    do:
      {Phoenix.Controller.status_message_from_template(template),
       "Volte ao início e tente de novo."}
end
