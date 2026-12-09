defmodule NexoFocoWeb.SalaLive do
  @moduledoc """
  A sala (`/salas/:codigo`): lobby e sessão ao vivo. O HTML fica ao lado, em
  `sala_live.html.heex`.

  Quem está na sala vem do `NexoFocoWeb.Presence`. Cada aba conectada marca a pessoa
  como presente, e cada entrada ou saída chega como `presence_diff` e redesenha as
  listas de participantes, sem recarregar a página.

  Metas, "Estou pronto", o começo da sessão, pausar, retomar e pular passam pelo
  processo da sala (`NexoFoco.SalaAoVivo`). A aba manda o comando para o processo e
  não muda nada sozinha: o processo avisa todas as abas da sala, inclusive a que
  mandou, e cada uma se redesenha com o estado novo. Assim todo mundo vê a mesma
  coisa.

  ## Relógio

  O painel do relógio (fase, ciclo, bolinhas e botões) é desenhado pelo servidor.
  Só a contagem, o número e o anel, anda no navegador, pelo hook `.Contagem` (no
  HTML): o servidor manda nos `data-*` quanto falta para a fase acabar, e o hook
  conta para baixo a partir daí. Quem troca a fase é o processo da sala, no horário
  de `fase_fim`, e a troca chega a todas as abas pelo aviso dele. Como a aba lê o
  tempo do processo ao montar, recarregar a página ou reconectar volta ao tempo
  certo.

  ## Fim da sessão

  Quando a sessão termina, pelo fim do último ciclo ou porque o anfitrião encerrou,
  o processo da sala grava o resultado e manda o último aviso, com o id da sessão
  gravada. Cada aba que recebe esse aviso vai para o resumo (`/historico/:id`), então
  todos chegam ao mesmo resumo, sem ninguém precisar clicar. No fim do último ciclo,
  a aba espera um pouco antes de ir (`@espera_do_resumo_ms`), mostrando a sessão
  concluída enquanto toca o som do fim.

  O `sala.js` cuida do quadro "Atividade" e das janelas. A LiveView avisa o script
  com `push_event`: `atividade` (um acontecimento para o quadro) e `meta_adicionada`
  (limpa o campo da meta).

  ## Avisos de fim de fase

  Quando o tempo de uma fase acaba, cada aba recebe `fim_da_fase`, e o
  `assets/js/avisos.js` toca um som e, se a pessoa estiver em outra aba ou em outro
  programa, mostra uma notificação. O aviso vem desta mensagem do processo, e não da
  contagem do navegador, porque o navegador atrasa os timers das abas em segundo
  plano. No fim do último ciclo chega `fim_da_sessao`, com um som próprio.
  """
  use NexoFocoWeb, :live_view

  alias NexoFoco.SalaAoVivo
  alias NexoFoco.Salas
  alias NexoFocoWeb.Presence
  alias Phoenix.Socket.Broadcast

  # Quanto a aba fica na sala depois do fim do último ciclo, antes de ir para o resumo:
  # o tempo do som do fim tocar inteiro. Trocar de página antes cortaria o som, e a
  # página nova não pode tocar sozinha (o navegador só deixa tocar som numa página
  # depois de um clique nela). Nos testes é 0 (config/test.exs).
  @espera_do_resumo_ms Application.compile_env(
                         :nexofoco,
                         [__MODULE__, :espera_do_resumo_ms],
                         2_000
                       )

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
            entrar_na_sala_ao_vivo(sala, eu)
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

        {:ok, socket}
    end
  end

  # Abre o processo da sala (ou acha o que já está aberto) e lê o estado. A inscrição
  # vem antes da leitura, para nenhum aviso cair entre as duas. Quem chega com a
  # sessão em andamento entra nos participantes, para ir para o histórico dela.
  defp entrar_na_sala_ao_vivo(sala, eu) do
    {:ok, _pid} = SalaAoVivo.abrir(sala)
    SalaAoVivo.inscrever(sala.codigo)
    SalaAoVivo.participar(sala.codigo, eu.id)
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

  def handle_event("pausar", _params, socket) do
    socket.assigns.sala.codigo |> SalaAoVivo.pausar() |> responder(socket)
  end

  def handle_event("retomar", _params, socket) do
    socket.assigns.sala.codigo |> SalaAoVivo.retomar() |> responder(socket)
  end

  # Pula a fase que está na tela. Se outra pessoa pulou antes, ou se o tempo acabou
  # nesse meio-tempo, o processo recusa, em vez de pular a fase seguinte também.
  def handle_event("pular", _params, socket) do
    %{sala: sala, estado: estado} = socket.assigns

    sala.codigo
    |> SalaAoVivo.pular(de: {estado.fase, estado.ciclo})
    |> responder(socket)
  end

  # Só o anfitrião tem o botão, e o processo confere de novo. O resumo chega pelo
  # último aviso da sala (handle_info), para todas as abas ao mesmo tempo.
  def handle_event("encerrar", _params, socket) do
    %{sala: sala, usuario_atual: eu} = socket.assigns

    sala.codigo |> SalaAoVivo.encerrar(eu.id) |> responder(socket)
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
  defp mensagem(:so_o_anfitriao), do: "Só o anfitrião pode começar ou encerrar a sessão."

  defp mensagem(:faltam_prontos),
    do: "Ainda tem gente se preparando. A sessão começa quando todos estiverem prontos."

  defp mensagem(:nao_esta_em_andamento), do: "A sessão não está em andamento."
  defp mensagem(:outra_fase), do: "A fase já tinha mudado. Confira o relógio."
  defp mensagem(:ja_comecou), do: "A sessão já começou."
  defp mensagem(:sala_fechada), do: "A sala foi fechada. Recarregue a página para abrir de novo."

  ## Avisos

  # A diferença traz só quem entrou e quem saiu. Ler a lista inteira de novo é mais
  # simples e já resolve a pessoa com duas abas, que só sai quando fecha a última.
  @impl true
  def handle_info(%Broadcast{event: "presence_diff"}, socket) do
    {:noreply, listar_presentes(socket)}
  end

  # O último aviso da sala: a sessão terminou, e o processo já gravou o resultado e
  # parou. Todo mundo vai para o resumo da sessão gravada.
  #
  # No fim do último ciclo, a aba avisa (som e notificação) e mostra a sessão
  # concluída por um instante antes de ir. Se o anfitrião encerrou, vai na hora.
  def handle_info({:sala_ao_vivo, _evento, %SalaAoVivo{fase: :concluida} = estado}, socket) do
    Process.send_after(self(), {:ir_para_o_resumo, estado}, @espera_do_resumo_ms)
    {:noreply, socket |> avisar_fim_da_sessao(estado) |> assign_estado(estado)}
  end

  def handle_info({:sala_ao_vivo, _evento, %SalaAoVivo{fase: :encerrada} = estado}, socket) do
    {:noreply, ir_para_o_resumo(socket, estado)}
  end

  def handle_info({:ir_para_o_resumo, estado}, socket) do
    {:noreply, ir_para_o_resumo(socket, estado)}
  end

  # O processo da sala mudou: redesenha com o estado novo
  def handle_info({:sala_ao_vivo, evento, estado}, socket) do
    socket =
      socket
      |> avisar_metas_concluidas(socket.assigns.estado, estado)
      |> avisar_relogio(evento, estado)
      |> avisar_fim_da_fase(evento, estado)
      |> assign_estado(estado)

    {:noreply, socket}
  end

  # O resumo fica numa página comum (SessaoController), fora da LiveView: por isso
  # redirect, e não push_navigate
  defp ir_para_o_resumo(socket, %{sessao_id: nil}) do
    socket
    |> put_flash(:error, "Não foi possível salvar o resultado desta sessão.")
    |> redirect(to: ~p"/historico")
  end

  defp ir_para_o_resumo(socket, estado) do
    socket
    |> put_flash(:info, texto_do_fim(estado.fase))
    |> redirect(to: ~p"/historico/#{estado.sessao_id}")
  end

  defp texto_do_fim(:concluida), do: "Sessão concluída! O resultado está no histórico de todos."
  defp texto_do_fim(:encerrada), do: "Sessão encerrada. O resultado está no histórico de todos."

  # O que aconteceu com o relógio vai para o quadro "Atividade" de todos
  defp avisar_relogio(socket, evento, estado) do
    textos =
      case evento do
        :comecou -> ["Sessão iniciada."]
        :pausou -> ["Relógio pausado."]
        :retomou -> ["Relógio retomado."]
        :pulou -> ["Fase pulada.", texto_da_troca(estado)]
        :fase_mudou -> [texto_da_troca(estado)]
        _outro -> []
      end

    Enum.reduce(textos, socket, &avisar_atividade(&2, &1, estado))
  end

  defp texto_da_troca(%{fase: :intervalo}), do: "Intervalo iniciado."
  defp texto_da_troca(%{fase: :foco, ciclo: ciclo}), do: "Ciclo #{ciclo} iniciado."

  # O tempo da fase acabou: som e notificação em cada aba (assets/js/avisos.js).
  # Pausar e pular não avisam, porque foi alguém da sala que clicou.
  defp avisar_fim_da_fase(socket, :fase_mudou, %{fase: fase} = estado)
       when fase in [:foco, :intervalo] do
    push_event(socket, "fim_da_fase", aviso_de_fase(estado))
  end

  defp avisar_fim_da_fase(socket, _evento, _estado), do: socket

  defp aviso_de_fase(%{fase: :intervalo, sala: sala}) do
    %{
      som: "intervalo",
      titulo: "Fim do foco",
      corpo: "Hora do intervalo de #{sala.intervalo_min} min em #{sala.nome}."
    }
  end

  defp aviso_de_fase(%{fase: :foco, ciclo: ciclo, sala: sala}) do
    %{
      som: "foco",
      titulo: "Fim do intervalo",
      corpo: "Ciclo #{ciclo} de #{sala.ciclos} em #{sala.nome}: hora de voltar ao foco."
    }
  end

  # Só quando o grupo chega ao fim do último ciclo. Se o anfitrião encerra antes, foi
  # um clique, como pausar e pular.
  defp avisar_fim_da_sessao(socket, %{sala: sala}) do
    push_event(socket, "fim_da_sessao", %{
      som: "fim",
      titulo: "Sessão concluída",
      corpo: "Fim do último ciclo em #{sala.nome}. O resumo da sessão vai abrir."
    })
  end

  defp avisar_atividade(socket, texto, estado) do
    push_event(socket, "atividade", %{texto: texto, momento: momento_da_sessao(estado)})
  end

  # Há quanto tempo a sessão começou, pausas incluídas: "12:34"
  defp momento_da_sessao(%{iniciada_em: nil}), do: nil

  defp momento_da_sessao(estado) do
    segundos = DateTime.diff(DateTime.utc_now(), estado.iniciada_em, :second)
    minutos_e_segundos(max(segundos, 0))
  end

  # Com a sessão em andamento, cada meta que acabou de ser concluída vai para o
  # quadro "Atividade" de todos
  defp avisar_metas_concluidas(socket, antes, depois) do
    if SalaAoVivo.em_andamento?(depois) do
      ja_concluidas = for meta <- antes.metas, meta.concluida, into: MapSet.new(), do: meta.id

      depois.metas
      |> Enum.filter(&(&1.concluida and not MapSet.member?(ja_concluidas, &1.id)))
      |> Enum.reduce(socket, fn meta, socket ->
        avisar_atividade(socket, "#{nome_de(socket, meta.usuario_id)} concluiu uma meta.", depois)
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
      contagem: contagem(estado),
      eu_pronto?: SalaAoVivo.pronto?(estado, eu.id),
      minhas_metas: SalaAoVivo.metas_de(estado, eu.id)
    )
  end

  # O tempo que o hook .Contagem desenha, calculado quando o estado chega:
  #
  #   * fim - o horário de fim da fase, em milissegundos desde 1970. O hook só
  #     recalcula quando ele (ou a pausa) muda, ou seja, quando a fase troca, pausa
  #     ou volta.
  #   * restante - quantos milissegundos faltam agora
  #   * duracao - quantos milissegundos a fase dura, para o anel
  #   * pausada - se o relógio está parado
  #
  # No lobby, o relógio fica parado no tempo cheio do foco, e depois do fim, zerado.
  defp contagem(%SalaAoVivo{fase_fim: nil} = estado) do
    duracao = estado.sala.foco_min * estado.ms_por_minuto
    restante = if estado.fase == :lobby, do: duracao, else: 0

    %{fim: nil, restante: restante, duracao: duracao, pausada: true}
  end

  defp contagem(estado) do
    %{
      fim: DateTime.to_unix(estado.fase_fim, :millisecond),
      restante: SalaAoVivo.restante_ms(estado),
      duracao: DateTime.diff(estado.fase_fim, estado.fase_inicio, :millisecond),
      pausada: SalaAoVivo.pausada?(estado)
    }
  end

  defp form_meta(titulo), do: to_form(%{"titulo" => titulo}, as: :meta)

  ## Contas para o HTML

  defp papel(%{id: id}, %{anfitriao_id: id}), do: "Anfitrião"
  defp papel(_pessoa, _sala), do: "Participante"

  defp total_de_presentes([_uma_pessoa]), do: "1 presente"
  defp total_de_presentes(presentes), do: "#{length(presentes)} presentes"

  defp no_lobby?(estado), do: estado.fase == :lobby

  defp no_intervalo?(estado), do: estado.fase == :intervalo

  defp texto_da_fase(estado) do
    if SalaAoVivo.pausada?(estado) do
      "Pausado"
    else
      case estado.fase do
        :intervalo -> "Intervalo"
        :concluida -> "Concluída"
        :encerrada -> "Encerrada"
        _foco_ou_lobby -> "Foco"
      end
    end
  end

  # As bolinhas dos ciclos: as de trás concluídas (com o check), a do ciclo atual
  # destacada. Quando a sessão é concluída, todas ficam concluídas.
  defp bolinha_concluida?(estado, n), do: n < estado.ciclo or estado.fase == :concluida
  defp bolinha_atual?(estado, n), do: n == estado.ciclo and estado.fase != :concluida

  # 1 500 000 ms → "25:00". Arredonda para cima, como o hook: "00:01" até o último
  # instante da fase.
  defp formatar_relogio(ms), do: minutos_e_segundos(div(ms + 999, 1000))

  defp minutos_e_segundos(segundos) do
    minutos = segundos |> div(60) |> Integer.to_string() |> String.pad_leading(2, "0")
    resto = segundos |> rem(60) |> Integer.to_string() |> String.pad_leading(2, "0")
    "#{minutos}:#{resto}"
  end

  # O comprimento da borda do anel (2 × 3,14 × raio 143), o mesmo do hook e do CSS.
  # Quanto mais o anel "esvazia", maior o deslocamento.
  @circunferencia 898.5

  defp deslocamento_do_anel(%{restante: restante, duracao: duracao}) do
    Float.round(@circunferencia * (1 - restante / duracao), 2)
  end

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
