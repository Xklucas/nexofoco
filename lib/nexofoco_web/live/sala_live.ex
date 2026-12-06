defmodule NexoFocoWeb.SalaLive do
  @moduledoc """
  A sala (`/salas/:codigo`): lobby e sessão ao vivo. O HTML fica ao lado, em
  `sala_live.html.heex`.

  Quem está na sala vem do `NexoFocoWeb.Presence`. Cada aba conectada marca a pessoa
  como presente, e cada entrada ou saída chega como `presence_diff` e redesenha as
  listas de participantes, sem recarregar a página.

  Metas, "Estou pronto" e o começo da sessão passam pelo processo da sala
  (`NexoFoco.SalaAoVivo`). A aba manda o comando para o processo e não muda nada
  sozinha: o processo avisa todas as abas da sala, inclusive a que mandou, e cada
  uma se redesenha com o estado novo. Assim todo mundo vê a mesma coisa.

  O cronômetro ainda roda no navegador, pelo `sala.js`, até a C4 (#17). A LiveView
  avisa o script quando a sessão começa (evento `sessao_comecou`) e quando há algo
  para o quadro "Atividade" (evento `atividade`). As partes que o script muda (o
  relógio, a atividade e as janelas) têm `phx-update="ignore"`, para as
  atualizações da LiveView não desfazerem o que ele fez.
  """
  use NexoFocoWeb, :live_view

  alias NexoFoco.SalaAoVivo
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
        eu = socket.assigns.usuario_atual

        # Só a LiveView conectada entra na sala e abre o processo dela. A primeira
        # carga (HTTP) é uma página pronta, sem processo vivo para manter a presença:
        # ela só lê o estado, se a sala já estiver aberta.
        estado =
          if connected?(socket) do
            # Inscreve antes de entrar, para não perder quem chegar nesse meio-tempo
            Presence.inscrever(sala.codigo)
            Presence.entrar(sala.codigo, eu)
            entrar_na_sala_ao_vivo(sala)
          else
            SalaAoVivo.estado(sala.codigo) || %SalaAoVivo{sala: sala}
          end

        socket =
          socket
          |> assign(
            page_title: sala.nome,
            sala: sala,
            anfitriao?: eu.id == sala.anfitriao_id,
            form_meta: form_meta(""),
            erro_meta: nil
          )
          |> listar_presentes()
          |> assign_estado(estado)

        # Quem chega com a sessão em andamento também liga o cronômetro do sala.js.
        # Ele começa do zero: o tempo certo vem com a C4 (#17).
        socket =
          if connected?(socket) and SalaAoVivo.em_andamento?(estado),
            do: push_event(socket, "sessao_comecou", %{}),
            else: socket

        {:ok, socket}
    end
  end

  # Abre o processo da sala (ou acha o que já está aberto) e lê o estado. A inscrição
  # vem antes da leitura, para nenhum aviso cair entre as duas.
  defp entrar_na_sala_ao_vivo(sala) do
    {:ok, _pid} = SalaAoVivo.abrir(sala)
    SalaAoVivo.inscrever(sala.codigo)
    SalaAoVivo.estado(sala.codigo) || %SalaAoVivo{sala: sala}
  end

  ## Comandos: cada clique vira um comando para o processo da sala

  @impl true
  def handle_event("marcar_pronto", _params, socket) do
    %{sala: sala, usuario_atual: eu, eu_pronto?: eu_pronto?} = socket.assigns

    sala.codigo
    |> SalaAoVivo.marcar_pronto(eu.id, not eu_pronto?)
    |> responder(socket)
  end

  def handle_event("comecar", _params, socket) do
    %{sala: sala, usuario_atual: eu} = socket.assigns

    # Quem está na sala lido na hora do clique, e não a lista da tela, que pode
    # estar um aviso atrasada
    presentes = sala.codigo |> Presence.presentes() |> Map.keys()

    sala.codigo
    |> SalaAoVivo.comecar(eu.id, presentes)
    |> responder(socket)
  end

  def handle_event("adicionar_meta", %{"meta" => %{"titulo" => titulo}}, socket) do
    %{sala: sala, usuario_atual: eu} = socket.assigns

    case SalaAoVivo.adicionar_meta(sala.codigo, eu.id, titulo) do
      {:ok, _meta} ->
        # O campo em que a pessoa digitou fica com o texto, porque a LiveView não
        # muda o campo que está com o foco. O sala.js limpa ao receber este evento.
        {:noreply,
         socket
         |> assign(form_meta: form_meta(""), erro_meta: nil)
         |> push_event("meta_adicionada", %{})}

      {:error, motivo} ->
        {:noreply, assign(socket, form_meta: form_meta(titulo), erro_meta: mensagem(motivo))}
    end
  end

  def handle_event("marcar_meta", %{"id" => id, "concluida" => concluida}, socket) do
    %{sala: sala, usuario_atual: eu} = socket.assigns

    com_id(id, socket, fn meta_id ->
      SalaAoVivo.marcar_meta(sala.codigo, eu.id, meta_id, concluida == "true")
    end)
  end

  def handle_event("remover_meta", %{"id" => id}, socket) do
    %{sala: sala, usuario_atual: eu} = socket.assigns

    com_id(id, socket, fn meta_id -> SalaAoVivo.remover_meta(sala.codigo, eu.id, meta_id) end)
  end

  # O id da meta chega da página como texto. Um id que não é número não é de
  # nenhuma meta.
  defp com_id(id, socket, comando) do
    case Integer.parse(id) do
      {meta_id, ""} -> meta_id |> comando.() |> responder(socket)
      _ -> responder({:error, :meta_nao_encontrada}, socket)
    end
  end

  # Deu certo: não há nada a fazer aqui, porque o estado novo chega pelo aviso da
  # sala (handle_info), como para todas as outras abas.
  defp responder(:ok, socket), do: {:noreply, socket}

  defp responder({:error, motivo}, socket),
    do: {:noreply, put_flash(socket, :error, mensagem(motivo))}

  defp mensagem(:titulo_vazio), do: "Escreva a meta antes de adicionar."
  defp mensagem(:titulo_longo), do: "A meta pode ter até 150 caracteres."
  defp mensagem(:metas_demais), do: "Você chegou ao limite de 20 metas."
  defp mensagem(:meta_nao_encontrada), do: "Essa meta não está mais na sala."
  defp mensagem(:so_o_anfitriao), do: "Só o anfitrião pode começar a sessão."

  defp mensagem(:faltam_prontos),
    do: "Ainda tem gente se preparando. A sessão começa quando todos estiverem prontos."

  defp mensagem(:ja_comecou), do: "A sessão já começou."
  defp mensagem(:sessao_terminou), do: "A sessão já terminou."
  defp mensagem(:sala_fechada), do: "A sala foi fechada. Recarregue a página para abrir de novo."

  ## Avisos

  # A diferença traz só quem entrou e quem saiu. Ler a lista inteira de novo é mais
  # simples e já resolve a pessoa com duas abas, que só sai quando fecha a última.
  @impl true
  def handle_info(%Broadcast{event: "presence_diff"}, socket) do
    {:noreply, listar_presentes(socket)}
  end

  # O processo da sala mudou: redesenha com o estado novo
  def handle_info({:sala_ao_vivo, evento, estado}, socket) do
    socket =
      socket
      |> avisar_metas_concluidas(socket.assigns.estado, estado)
      |> assign_estado(estado)

    socket =
      if evento == :comecou,
        do: push_event(socket, "sessao_comecou", %{}),
        else: socket

    {:noreply, socket}
  end

  # Com a sessão em andamento, cada meta que acabou de ser concluída vai para o
  # quadro "Atividade" de todos
  defp avisar_metas_concluidas(socket, antes, depois) do
    if SalaAoVivo.em_andamento?(depois) do
      ja_concluidas = for meta <- antes.metas, meta.concluida, into: MapSet.new(), do: meta.id

      depois.metas
      |> Enum.filter(&(&1.concluida and not MapSet.member?(ja_concluidas, &1.id)))
      |> Enum.reduce(socket, fn meta, socket ->
        texto = "#{nome_de(socket, meta.usuario_id)} concluiu uma meta."
        push_event(socket, "atividade", %{texto: texto})
      end)
    else
      socket
    end
  end

  defp nome_de(socket, usuario_id) do
    Enum.find_value(socket.assigns.presentes, "Alguém", &(&1.id == usuario_id && &1.nome))
  end

  ## Estado da tela

  # A pessoa da aba entra na lista mesmo antes de conectar, para a primeira carga já
  # mostrar a linha "(você)".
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

  defp assign_estado(socket, estado) do
    eu = socket.assigns.usuario_atual

    assign(socket,
      estado: estado,
      eu_pronto?: SalaAoVivo.pronto?(estado, eu.id),
      minhas_metas: SalaAoVivo.metas_de(estado, eu.id)
    )
  end

  defp form_meta(titulo), do: to_form(%{"titulo" => titulo}, as: :meta)

  ## Contas para o HTML

  defp papel(%{id: id}, %{anfitriao_id: id}), do: "Anfitrião"
  defp papel(_pessoa, _sala), do: "Participante"

  defp total_de_presentes([_uma_pessoa]), do: "1 presente"
  defp total_de_presentes(presentes), do: "#{length(presentes)} presentes"

  defp no_lobby?(estado), do: estado.fase == :lobby

  defp pronto?(estado, pessoa), do: SalaAoVivo.pronto?(estado, pessoa.id)

  # A mesma regra que o processo usa para deixar começar
  defp todos_prontos?(estado, presentes) do
    SalaAoVivo.todos_prontos?(estado, Enum.map(presentes, & &1.id))
  end

  defp contagem_de_prontos(estado, presentes) do
    prontos = Enum.count(presentes, &pronto?(estado, &1))

    case length(presentes) do
      1 -> "#{prontos} de 1 pessoa pronta"
      total -> "#{prontos} de #{total} pessoas prontas"
    end
  end

  defp concluidas(metas), do: Enum.count(metas, & &1.concluida)

  # "concluídas/total", como no selo das metas: 1/3
  defp progresso(metas), do: "#{concluidas(metas)}/#{length(metas)}"

  defp porcentagem([]), do: 0
  defp porcentagem(metas), do: round(concluidas(metas) * 100 / length(metas))

  # Uma meta da pessoa da aba: caixa de marcar, título e, no lobby, botão de remover
  attr :id, :string, required: true
  attr :meta, :map, required: true
  attr :removivel, :boolean, default: false

  defp linha_meta(assigns) do
    ~H"""
    <div class={["goal-row", @meta.concluida && "done"]} id={@id}>
      <label>
        <input
          type="checkbox"
          checked={@meta.concluida}
          phx-click="marcar_meta"
          phx-value-id={@meta.id}
          phx-value-concluida={to_string(not @meta.concluida)}
        /><span>{@meta.titulo}</span>
      </label>
      <button
        :if={@removivel}
        class="icon-btn"
        phx-click="remover_meta"
        phx-value-id={@meta.id}
        aria-label="Remover meta"
      ><svg class="icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M3 6h18M8 6V3h8v3M5 6l1 15h12l1-15M10 10v7m4-7v7" /></svg></button>
    </div>
    """
  end
end
