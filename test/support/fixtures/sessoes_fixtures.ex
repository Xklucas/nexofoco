defmodule NexoFoco.SessoesFixtures do
  @moduledoc """
  Cria sessões já terminadas para os testes.
  """
  alias NexoFoco.Sessoes

  @doc """
  Um `resultado` válido para `NexoFoco.Sessoes.registrar_sessao/2`: uma sessão
  concluída de 1h55, sem participantes nem metas. Os campos de `attrs` substituem os padrões.
  """
  def resultado_de_sessao(attrs \\ %{}) do
    inicio = ~U[2026-12-01 18:00:00Z]

    Enum.into(attrs, %{
      iniciada_em: inicio,
      encerrada_em: DateTime.add(inicio, 115, :minute),
      motivo: "concluida",
      ciclos_concluidos: 4,
      fases_puladas: 0,
      foco_segundos: 6000,
      participantes: [],
      metas: []
    })
  end

  def sessao_fixture(sala, attrs \\ %{}) do
    {:ok, sessao} = Sessoes.registrar_sessao(sala, resultado_de_sessao(attrs))
    sessao
  end
end
