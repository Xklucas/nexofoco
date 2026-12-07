defmodule NexoFocoWeb.DashboardHTML do
  @moduledoc """
  Templates do `NexoFocoWeb.DashboardController`, um arquivo por ação em `dashboard_html/`.
  """
  use NexoFocoWeb, :html

  alias NexoFoco.Contas.Usuario

  # Os cartões de sala, as sessões recentes, os cartões de estatística e o gráfico
  # da semana são os mesmos de Minhas salas, do histórico e das Estatísticas:
  # <SalaHTML.sala ... />, <SessaoHTML.sessao ... />, <EstatisticaHTML.cartoes ... />
  # e <EstatisticaHTML.semana ... />
  alias NexoFocoWeb.EstatisticaHTML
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
