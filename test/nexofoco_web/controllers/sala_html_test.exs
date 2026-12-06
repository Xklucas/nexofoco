defmodule NexoFocoWeb.SalaHTMLTest do
  use ExUnit.Case, async: true

  alias NexoFoco.Salas
  alias NexoFoco.Salas.Sala
  alias NexoFocoWeb.SalaHTML

  # O formulário como o template recebe: o changeset depois de uma tentativa de gravar
  # (action preenchido) ou na primeira vez que a página abre (action nil).
  defp formulario(attrs, action) do
    %Sala{}
    |> Salas.change_sala(attrs)
    |> Map.put(:action, action)
    |> Phoenix.Component.to_form()
  end

  describe "erros/1" do
    test "traz a mensagem do campo depois de uma tentativa de gravar" do
      f = formulario(%{nome: ""}, :insert)

      assert SalaHTML.erros(f[:nome]) == "Dê um nome para a sala."
    end

    test "junta as mensagens de vários campos num texto só" do
      f = formulario(%{foco_min: 0, intervalo_min: 31, ciclos: 4}, :insert)

      assert SalaHTML.erros([f[:foco_min], f[:intervalo_min], f[:ciclos]]) ==
               "O foco deve ter de 1 a 120 minutos. O intervalo deve ter de 1 a 30 minutos."
    end

    test "fica vazio na primeira vez que o formulário abre" do
      f = formulario(%{nome: ""}, nil)

      assert SalaHTML.erros(f[:nome]) == ""
    end
  end

  test "temas/0 traz os temas do select na ordem do formulário" do
    assert hd(SalaHTML.temas()) == "Estudo em grupo"
    assert length(SalaHTML.temas()) == 6
  end
end
