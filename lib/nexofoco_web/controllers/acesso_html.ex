defmodule NexoFocoWeb.AcessoHTML do
  @moduledoc """
  Templates do `NexoFocoWeb.AcessoController`, um arquivo por ação em `acesso_html/`.
  """
  use NexoFocoWeb, :html

  embed_templates "acesso_html/*"
end
