defmodule NexoFocoWeb.Layouts do
  @moduledoc """
  Layouts do NexoFoco, em duas camadas:

    * `root.html.heex` (em `layouts/`) - o `<head>` comum a todas as páginas,
      aplicado pelo router (`put_root_layout`).
    * `app/1` - a casca das páginas internas (barra lateral, topo, janela de
      ajuda e scripts), chamada por cada template com `<Layouts.app>`.
      A tela de acesso não usa essa casca.
  """
  use NexoFocoWeb, :html

  alias NexoFoco.Contas.Usuario

  embed_templates "layouts/*"

  @doc """
  Casca das páginas internas: barra lateral, topo, janela de ajuda e scripts.

  O conteúdo entre as tags vai para dentro do `<main>`. Janelas (modais)
  próprias da página vão no slot `<:janelas>`. O `comum.js` é sempre carregado
  antes do `script` da página, porque os scripts das páginas usam funções dele.

      <Layouts.app
        flash={@flash}
        usuario_atual={@usuario_atual}
        total_salas={@total_salas}
        ativo={:salas}
        script="sala.js"
      >
        <h1>Conteúdo da página</h1>

        <:janelas>
          <div class="modal escondido" id="modal-exemplo">...</div>
        </:janelas>
      </Layouts.app>

  Valores de `ativo`: `:dashboard`, `:salas`, `:historico`, `:estatisticas`
  e `:configuracoes`. `@usuario_atual` e `@total_salas` vêm de
  `NexoFocoWeb.UsuarioAtual`, em todas as páginas internas.
  """
  attr :flash, :map, required: true, doc: "as mensagens flash"
  attr :usuario_atual, Usuario, required: true

  attr :total_salas, :integer,
    default: nil,
    doc: "o número ao lado de \"Minhas salas\" no menu; sem número, se for nil ou 0"

  attr :ativo, :atom, default: nil, doc: "item do menu marcado como ativo"
  attr :script, :string, default: nil, doc: "script da página, em priv/static/js"

  slot :inner_block, required: true
  slot :janelas, doc: "janelas (modais) próprias da página"

  def app(assigns) do
    assigns = assign(assigns, :iniciais, iniciais_do_nome(assigns.usuario_atual.nome))

    ~H"""
    <a class="skip-link" href="#conteudo">Pular para o conteúdo</a>
    <div class="app-shell">
      <%!-- Barra lateral: o item com a classe active vem do atributo ativo de cada página.
           O comum.js abre e fecha a barra no celular (classe open); o phx-update="ignore"
           impede que uma atualização da LiveView da sala a feche no meio do uso. --%>
      <aside class="sidebar" id="sidebar" phx-update="ignore">
        <a class="brand" href={~p"/dashboard"} aria-label="NexoFoco, início"><span class="brand-symbol"><svg
          viewBox="0 0 36 36"
          fill="none"
          aria-hidden="true"
        ><path
          d="M8 26V10h5l10 16V10h5v16h-5L13 10v16"
          stroke="currentColor"
          stroke-width="2.8"
          stroke-linejoin="round"
        /><circle cx="29" cy="6" r="2.5" fill="#eda77e" /></svg></span><span>Nexo<span class="brand-focus">Foco</span><span class="brand-dot">.</span></span></a>
        <nav aria-label="Navegação principal">
          <a class={["nav-item", @ativo == :dashboard && "active"]} href={~p"/dashboard"}><svg
            class="icon"
            viewBox="0 0 24 24"
            aria-hidden="true"
          ><rect x="3" y="3" width="7" height="7" rx="1.5" /><rect
            x="14"
            y="3"
            width="7"
            height="7"
            rx="1.5"
          /><rect x="3" y="14" width="7" height="7" rx="1.5" /><rect
            x="14"
            y="14"
            width="7"
            height="7"
            rx="1.5"
          /></svg><span>Visão geral</span></a>
          <a class={["nav-item", @ativo == :salas && "active"]} href={~p"/salas"}><svg
            class="icon"
            viewBox="0 0 24 24"
            aria-hidden="true"
          ><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2m20 0v-2a4 4 0 0 0-3-3.87" /><circle
            cx="9"
            cy="7"
            r="4"
          /><path d="M16 3.13a4 4 0 0 1 0 7.75" /></svg><span>Minhas salas</span><span
            :if={@total_salas not in [nil, 0]}
            class="nav-count"
            id="total-salas"
          >{@total_salas}</span></a>
          <a class={["nav-item", @ativo == :historico && "active"]} href={~p"/historico"}><svg
            class="icon"
            viewBox="0 0 24 24"
            aria-hidden="true"
          ><path d="M3 12a9 9 0 1 0 2.7-6.4L3 8m0-5v5h5m4-1v5l3 2" /></svg><span>Histórico</span></a>
          <a class={["nav-item", @ativo == :estatisticas && "active"]} href={~p"/estatisticas"}><svg
            class="icon"
            viewBox="0 0 24 24"
            aria-hidden="true"
          ><path d="M3 3v18h18M7 16v-4m5 4V7m5 9v-6" /></svg><span>Estatísticas</span></a>
        </nav>
        <div class="sidebar-bottom">
          <a class={["nav-item", @ativo == :configuracoes && "active"]} href={~p"/configuracoes"}><svg
            class="icon"
            viewBox="0 0 24 24"
            aria-hidden="true"
          ><path d="M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z" /><circle
            cx="12"
            cy="12"
            r="3"
          /></svg><span>Configurações</span></a>
          <button class="nav-item" id="botao-ajuda"><svg
            class="icon"
            viewBox="0 0 24 24"
            aria-hidden="true"
          ><circle cx="12" cy="12" r="9" /><path d="M9.1 9a3 3 0 0 1 5.8 1c0 2-3 2-3 4m0 3h.01" /></svg><span>Ajuda e sobre</span></button>
          <div class="sidebar-profile">
            <span class={["avatar", @usuario_atual.cor]} aria-hidden="true">{@iniciais}</span>
            <div><strong>{@usuario_atual.nome}</strong></div>
            <.form for={to_form(%{})} id="form-sair" action={~p"/acesso"} method="delete">
              <button type="submit" class="icon-btn" aria-label="Sair da conta">
                <svg class="icon" viewBox="0 0 24 24" aria-hidden="true">
                  <path d="M9 21H4V3h5m5 5 4 4-4 4m-6-4h12" />
                </svg>
              </button>
            </.form>
          </div>
        </div>
      </aside>

      <div class="workspace">
        <header class="topbar">
          <div class="breadcrumbs">
            <button class="icon-btn mobile-menu" id="botao-menu" aria-label="Abrir navegação"><svg
              class="icon"
              viewBox="0 0 24 24"
              aria-hidden="true"
            ><path d="M4 6h16M4 12h16M4 18h16" /></svg></button>
          </div>
          <div class="topbar-right">
            <a
              href={~p"/configuracoes"}
              class="profile-link"
              aria-label={"Perfil de #{@usuario_atual.nome}"}
            >
              <span class={["avatar small", @usuario_atual.cor]} aria-hidden="true">
                {@iniciais}
              </span>
              <span class="profile-name">{@usuario_atual.nome}</span>
            </a>
          </div>
        </header>

        <main class="main-content" id="conteudo" tabindex="-1">
          <.flash_group flash={@flash} />
          {render_slot(@inner_block)}
        </main>
      </div>
    </div>

    <%!-- Janela "Ajuda e sobre": aparece quando comum.js remove a classe escondido --%>
    <div class="modal escondido" id="modal-ajuda" phx-update="ignore">
      <div class="modal-box">
        <div class="modal-header">
          <h2>Como funciona</h2>
          <button class="icon-btn fechar-modal" aria-label="Fechar"><svg
            class="icon"
            viewBox="0 0 24 24"
            aria-hidden="true"
          ><path d="m6 6 12 12M6 18 18 6" /></svg></button>
        </div>
        <ol class="help-steps">
          <li>Crie uma sala e defina os tempos.</li>
          <li>Compartilhe o código com o grupo.</li>
          <li>Adicione metas e marque que está pronto.</li>
          <li>Consulte o resumo ao final.</li>
        </ol>
        <p class="muted">
          Projeto acadêmico INF321<br />Otávio Silva Bitencourt · Mateus José Dias · Lucas Carvalho de Góes
        </p>
        <div class="modal-actions">
          <button class="btn btn-outline fechar-modal">Voltar</button>
        </div>
      </div>
    </div>

    {render_slot(@janelas)}

    <script src={~p"/js/comum.js"}>
    </script>
    <script :if={@script} src={~p"/js/#{@script}"}>
    </script>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} class="flash-group">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title="Sem conexão"
        phx-disconnected={
          JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
          |> JS.show(to: ".phx-client-error #client-error", display: "flex")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        Tentando reconectar…
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title="Conexão interrompida"
        phx-disconnected={
          JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
          |> JS.show(to: ".phx-server-error #server-error", display: "flex")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        Tentando reconectar…
      </.flash>
    </div>
    """
  end
end
