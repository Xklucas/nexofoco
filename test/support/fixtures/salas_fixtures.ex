defmodule NexoFoco.SalasFixtures do
  @moduledoc """
  Cria salas para os testes.
  """
  import NexoFoco.ContasFixtures

  alias NexoFoco.Repo
  alias NexoFoco.Salas

  def atributos_de_sala(attrs \\ %{}) do
    Enum.into(attrs, %{
      nome: "Revisão de Cálculo II",
      tema: "Matemática",
      foco_min: 25,
      intervalo_min: 5,
      ciclos: 4
    })
  end

  @doc """
  Cria uma sala com `NexoFoco.Salas.criar_sala/2`.

  Opções além dos campos da sala:
    * `:anfitriao` - o dono (padrão: um usuário novo)
    * `:codigo` - troca o código sorteado por um fixo, como `"NX4K7Q"`
  """
  def sala_fixture(attrs \\ %{}) do
    {anfitriao, attrs} = Map.pop_lazy(Map.new(attrs), :anfitriao, &usuario_fixture/0)
    {codigo, attrs} = Map.pop(attrs, :codigo)

    {:ok, sala} = Salas.criar_sala(anfitriao, atributos_de_sala(attrs))

    if codigo do
      sala |> Ecto.Changeset.change(codigo: codigo) |> Repo.update!()
    else
      sala
    end
  end
end
