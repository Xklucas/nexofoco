defmodule NexoFocoWeb.SalaHTML do
  @moduledoc """
  Templates do `NexoFocoWeb.SalaController`, um arquivo por ação em `sala_html/`.
  """
  use NexoFocoWeb, :html

  embed_templates "sala_html/*"
end
