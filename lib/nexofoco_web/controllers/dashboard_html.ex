defmodule NexoFocoWeb.DashboardHTML do
  @moduledoc """
  Templates do `NexoFocoWeb.DashboardController`, um arquivo por ação em `dashboard_html/`.
  """
  use NexoFocoWeb, :html

  alias NexoFoco.Contas.Usuario

  # Os cartões de sala e as sessões recentes são os mesmos de Minhas salas e do
  # histórico: <SalaHTML.sala ... /> e <SessaoHTML.sessao ... />
  alias NexoFocoWeb.SalaHTML
  alias NexoFocoWeb.SessaoHTML

  embed_templates "dashboard_html/*"

  @doc "O primeiro nome, para a saudação: `\"Lucas Góes\"` → `\"Lucas\"`."
  def primeiro_nome(%Usuario{nome: nome}) do
    nome
    |> String.split(" ")
    |> Enum.at(0)
  end
end
