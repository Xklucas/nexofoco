defmodule NexoFocoWeb.SalaHTML do
  @moduledoc """
  Templates do `NexoFocoWeb.SalaController`, um arquivo por ação em `sala_html/`,
  e as funções auxiliares do formulário "Criar sala".
  """
  use NexoFocoWeb, :html

  alias NexoFoco.Salas.Sala

  embed_templates "sala_html/*"

  @doc "Os temas do select de \"Criar sala\", os mesmos que o changeset aceita."
  def temas, do: Sala.temas()

  @doc """
  As mensagens de erro de um ou mais campos do formulário, traduzidas por
  `translate_error/1` e juntas num texto só: `erros(f[:nome])` → `"Dê um nome para a sala."`.

  Fica vazio (`""`) na primeira vez que o formulário abre: o Phoenix só mostra os
  erros depois de uma tentativa de gravar (`changeset.action` preenchido).
  """
  def erros(campos) when is_list(campos) do
    campos
    |> Enum.flat_map(fn campo -> campo.errors end)
    |> Enum.map_join(" ", &translate_error/1)
  end

  def erros(campo), do: erros([campo])
end
