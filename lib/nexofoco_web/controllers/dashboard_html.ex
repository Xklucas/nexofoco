defmodule NexoFocoWeb.DashboardHTML do
  @moduledoc """
  Templates do `NexoFocoWeb.DashboardController`, um arquivo por ação em `dashboard_html/`.
  """
  use NexoFocoWeb, :html

  # As sessões recentes usam a linha do histórico: <SessaoHTML.sessao ... />
  alias NexoFocoWeb.SessaoHTML

  embed_templates "dashboard_html/*"
end
