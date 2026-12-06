defmodule NexoFocoWeb.SalaLive do
  @moduledoc """
  A sala (`/salas/:codigo`): lobby e sessão ao vivo. O HTML fica ao lado, em
  `sala_live.html.heex`.

  Quem está na sala vem do `NexoFocoWeb.Presence`. Cada aba conectada marca a pessoa
  como presente, e cada entrada ou saída chega como `presence_diff` e redesenha as
  listas de participantes, sem recarregar a página.

  Metas, "Estou pronto" e o cronômetro ainda rodam no navegador, pelo `sala.js`, até a
  C3 (#16) e a C4 (#17). Por isso as partes do HTML que o `sala.js` muda têm
  `phx-update="ignore"`: sem isso, cada atualização da LiveView desfaria o que o
  script mudou (as metas criadas, o relógio, as janelas abertas).
  """
  use NexoFocoWeb, :live_view

  alias NexoFoco.Salas
  alias NexoFocoWeb.Presence
  alias Phoenix.Socket.Broadcast

  @impl true
  def mount(%{"codigo" => codigo}, _session, socket) do
    case Salas.buscar_por_codigo(codigo) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "Sala não encontrada. Confira o código e tente novamente.")
         |> redirect(to: ~p"/entrar")}

      sala ->
        # Só a LiveView conectada entra na sala. A primeira carga (HTTP) é uma página
        # pronta, sem processo vivo para manter a presença.
        if connected?(socket) do
          # Inscreve antes de entrar, para não perder quem chegar nesse meio-tempo
          Presence.inscrever(sala.codigo)
          Presence.entrar(sala.codigo, socket.assigns.usuario_atual)
        end

        {:ok,
         socket
         |> assign(page_title: sala.nome, sala: sala)
         |> listar_presentes()}
    end
  end

  # A diferença traz só quem entrou e quem saiu. Ler a lista inteira de novo é mais
  # simples e já resolve a pessoa com duas abas, que só sai quando fecha a última.
  @impl true
  def handle_info(%Broadcast{event: "presence_diff"}, socket) do
    {:noreply, listar_presentes(socket)}
  end

  # A pessoa da aba entra na lista mesmo antes de conectar, para a primeira carga já
  # mostrar a linha "(você)", que o sala.js usa.
  defp listar_presentes(socket) do
    %{sala: sala, usuario_atual: eu} = socket.assigns

    presentes =
      sala.codigo
      |> Presence.presentes()
      |> Map.put(eu.id, Presence.pessoa(eu))
      |> Map.values()
      |> Enum.map(fn pessoa ->
        Map.merge(pessoa, %{voce?: pessoa.id == eu.id, papel: papel(pessoa, sala)})
      end)
      |> Enum.sort_by(&{&1.papel != "Anfitrião", &1.nome})

    assign(socket, :presentes, presentes)
  end

  defp papel(%{id: id}, %{anfitriao_id: id}), do: "Anfitrião"
  defp papel(_pessoa, _sala), do: "Participante"

  defp total_de_presentes([_uma_pessoa]), do: "1 presente"
  defp total_de_presentes(presentes), do: "#{length(presentes)} presentes"
end
