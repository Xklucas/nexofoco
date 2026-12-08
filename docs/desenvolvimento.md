# NexoFoco · Guia de desenvolvimento

Como o código está organizado e o que cada parte espera das outras. Para instalar e rodar o projeto, veja o [README](../README.md).

- [Onde fica cada coisa](#onde-fica-cada-coisa)
- [Banco de dados e contextos](#banco-de-dados)
- [Sala ao vivo](#sala-ao-vivo)
- [Layouts](#layouts)
- [Testes](#testes)
- [Testes no navegador](#testes-no-navegador)

## Onde fica cada coisa

| Pasta | Conteúdo |
| --- | --- |
| `lib/nexofoco/` | O sistema: os contextos `Contas`, `Salas` e `Sessoes`, os schemas, o `Repo` e o processo das salas ao vivo (`SalaAoVivo`). |
| `lib/nexofoco_web/` | A interface web: router, controllers, templates, layouts, a LiveView da sala (`live/`) e a presença (`presence.ex`). |
| `priv/repo/` | As migrations (`migrations/`) e os dados de exemplo (`seeds.exs`). |
| `priv/static/` | CSS (`css/`), JavaScript (`js/`) e imagens (`images/`) servidos como arquivos. |
| `test/` | Testes ExUnit. |
| `e2e/` | Testes no navegador, com o Playwright. |
| `docs/` | Este guia. |
| `frontend/` | A versão estática original, só como referência. O site **não** usa esses arquivos. |

As páginas são separadas **por recurso**: um controller por recurso, uma ação por tela e um template por ação, em `lib/nexofoco_web/controllers/<recurso>_html/<ação>.html.heex`. A sala é a exceção: é uma LiveView, `NexoFocoWeb.SalaLive`, em `lib/nexofoco_web/live/sala_live.ex`, com o template ao lado (`sala_live.html.heex`).

| Rota | Controller e ação | Template | Script da página |
| --- | --- | --- | --- |
| `/` | `AcessoController.new` | `acesso_html/new` | `acesso.js` |
| `POST /cadastro` | `AcessoController.cadastrar` | `acesso_html/new` (se houver erro) | `acesso.js` |
| `POST /acesso` | `AcessoController.entrar` | `acesso_html/new` (se a senha não conferir) | `acesso.js` |
| `DELETE /acesso` | `AcessoController.sair` | Redireciona para `/` | — |
| `/dashboard` | `DashboardController.index` | `dashboard_html/index` | — |
| `/salas` | `SalaController.index` | `sala_html/index` | `salas.js` |
| `/salas/nova` | `SalaController.new` | `sala_html/new` | `criar.js` |
| `POST /salas` | `SalaController.create` | `sala_html/new` (se houver erro) | `criar.js` |
| `/entrar` | `EntradaController.new` | `entrada_html/new` | — |
| `POST /entrar` | `EntradaController.create` | `entrada_html/new` (se a sala não existir) | — |
| `/salas/:codigo` | `SalaLive` (LiveView) | `live/sala_live.html.heex` | `sala.js` |
| `/historico` | `SessaoController.index` | `sessao_html/index` | `historico.js` |
| `/historico/:id` | `SessaoController.show` | `sessao_html/show` | — |
| `/estatisticas` | `EstatisticaController.index` | `estatistica_html/index` | — |
| `GET /configuracoes` | `ConfiguracaoController.edit` | `configuracao_html/edit` | `configuracoes.js` |
| `PUT /configuracoes` | `ConfiguracaoController.update` | Redireciona após salvar nome e cor | — |

"Sessão" no código é sempre a sessão de estudo. O login fica com o `AcessoController`.

A sala fica em `/salas/:codigo` e vem do banco. Para criar uma, `/salas/nova` mostra o formulário e `POST /salas` grava a sala com `NexoFoco.Salas.criar_sala/2`: o anfitrião é o `@usuario_atual` e o código é sorteado no servidor. Depois de gravar, o site leva para `/salas/:codigo`. Se o changeset não passar, a página volta com os erros ao lado de cada campo. O `criar.js` só cuida do ritmo, dos ciclos e da prévia.

Para entrar numa sala que já existe, o formulário "Entrar com código", em `/entrar` e no dashboard, envia `POST /entrar` ao `EntradaController`. Entrar não grava nada, então o formulário não tem changeset: como no login, ele é montado no template com `to_form(%{}, as: :entrada)`. O servidor procura a sala com `NexoFoco.Salas.buscar_por_codigo/1`, que aceita minúsculas e espaços, e leva para `/salas/:codigo`. Se o código não existir, `/entrar` volta com o aviso no flash.

Minhas salas (`/salas`) e "Suas salas", no dashboard, listam as salas do `@usuario_atual` com `NexoFoco.Salas.listar_salas/1`: as que a pessoa criou e as em que já estudou, da mais recente para a mais antiga. O dashboard mostra as três primeiras. O cartão de uma sala é um componente, `sala_html/sala.html.heex` (`<SalaHTML.sala sala={sala} situacao={SalaHTML.situacao(sala)} />`), com o ritmo, os ciclos e quem estuda na sala: o anfitrião e quem já fez alguma sessão nela. O selo vem de `SalaHTML.situacao/1`: "Em sessão" quando o processo da sala ao vivo está com a sessão em andamento; "No lobby" quando o processo está no lobby com alguém na sala esperando (pela presença), ou numa sala que nunca teve sessão; e "Concluída" quando a sala já tem sessão gravada e ninguém está no lobby. O lobby só conta com alguém nele porque quem abre a sala depois do fim de uma sessão (pelo cartão, ou pelo "Voltar" do navegador, saindo do resumo) abre o processo de novo, e ele fica aberto depois que a pessoa sai. A classe do selo é a que o filtro do `salas.js` procura: a busca e os filtros continuam no navegador. Quem ainda não tem salas vê o estado vazio.

O resumo de uma sessão fica em `/historico/:id` e vem do banco. Só quem participou da sessão o vê: para os outros, `Sessoes.buscar_sessao!/2` não acha a sessão e a resposta é 404, como se ela não existisse (um 403 contaria que existe uma sessão com esse id). No fim de uma sessão, a sala leva todos os participantes para o resumo dela (veja "Fim da sessão", mais abaixo).

A linha de uma sessão é um componente, `sessao_html/sessao.html.heex`, usado no histórico e nas sessões recentes do dashboard (`<SessaoHTML.sessao sessao={sessao} usuario={@usuario_atual} />`). As funções que formatam datas, durações e metas ficam em `NexoFocoWeb.SessaoHTML`. Os horários aparecem em UTC, como estão no banco.

As estatísticas (`/estatisticas`) e os cartões e o gráfico "Foco na semana" do dashboard vêm das consultas de `NexoFoco.Sessoes`, que contam só as sessões de que o `@usuario_atual` participou:

| Consulta | Devolve | Onde aparece |
| --- | --- | --- |
| `totais/1` | `%{sessoes: 6, foco_segundos: 35100}` | Tempo total de foco e o cartão "Sessões" |
| `contar_metas/1` | `%{concluidas: 10, total: 12}`, só as metas da pessoa | Cartões "Metas concluídas" e "Taxa de conclusão" |
| `foco_por_dia/1` | O foco de cada um dos últimos 7 dias, de 6 dias atrás até hoje | Gráfico dos 7 dias e o cartão "Foco nesta semana", que é a soma das barras |
| `foco_por_tema/1` | `[{"Computação", 18000}, ...]`, do maior foco para o menor | Foco por tema |
| `foco_por_sala/1` | `[{%Sala{}, 18000, 2}, ...]`, com o foco e as sessões de cada sala | Foco por sala |

Quem participa de uma sessão conta o foco dela inteiro (`foco_segundos`). Cada sessão conta no dia em que começou, e os dias são os do calendário em UTC. O filtro "Últimos 7 dias" do histórico usa a mesma conta, então mostra as mesmas sessões do gráfico. A taxa de conclusão é a parte das metas concluídas; sem metas, o cartão mostra um traço. Os quatro cartões e o gráfico são componentes de `NexoFocoWeb.EstatisticaHTML`, usados nas duas páginas: `<EstatisticaHTML.cartoes totais={@totais} metas={@metas} dias={@foco_por_dia} />` e `<EstatisticaHTML.semana dias={@foco_por_dia} />`.

Com o seed, as três contas veem os mesmos números: 9h 45min de foco total, 6 sessões, 10 de 12 metas (83%) e 5h 45min nos últimos 7 dias. Por tema, são 5h 00min de Computação, 2h 30min de Matemática e 2h 15min de Leitura, com 2 sessões em cada sala. O seed data as sessões a partir do dia em que roda, então os números da semana mudam com o passar dos dias.

No `router.ex`, as rotas ficam em blocos comentados, um por frente do plano. Cada pessoa mexe no seu bloco, para os merges não se atropelarem.

## Banco de dados

| Tabela | Schema | O que guarda |
| --- | --- | --- |
| `usuarios` | `Contas.Usuario` | Nome, e-mail único, hash da senha (`Pbkdf2`) e cor do avatar. |
| `salas` | `Salas.Sala` | Nome, tema, minutos de foco e de intervalo, ciclos, código de convite único e anfitrião. |
| `sessoes` | `Sessoes.Sessao` | Uma sessão que já terminou: início, fim, motivo (`concluida` ou `encerrada`), ciclos feitos e planejados, fases puladas e segundos de foco. |
| `participacoes` | `Sessoes.Participacao` | Quem estudou em cada sessão. |
| `metas` | `Sessoes.Meta` | A meta de cada pessoa numa sessão, feita ou não. |

Controllers e LiveViews não usam o `Repo` direto: chamam as funções dos contextos. Estas são o contrato entre as frentes, então mudar o nome ou o retorno de uma delas quebra o trabalho de outra pessoa:

```elixir
NexoFoco.Salas.criar_sala(anfitriao, attrs)          # {:ok, %Sala{}} | {:error, changeset}
NexoFoco.Salas.buscar_por_codigo(codigo)             # %Sala{} | nil (aceita minúsculas e espaços)
NexoFoco.Salas.listar_salas(usuario)                 # [%Sala{}] que criou ou em que estudou
NexoFoco.Salas.contar_salas(usuario)                 # quantas são essas salas (o número do menu)

NexoFoco.Sessoes.registrar_sessao(sala, resultado)   # {:ok, %Sessao{}} | {:error, changeset}
NexoFoco.Sessoes.listar_sessoes(usuario)             # [%Sessao{}], mais recentes primeiro
NexoFoco.Sessoes.buscar_sessao!(usuario, id)         # %Sessao{} com sala, metas e participantes,
                                                     # só se `usuario` participou (senão, 404)
```

O formato de `resultado` está na documentação de `registrar_sessao/2`, em `lib/nexofoco/sessoes.ex`.

Nas páginas internas, `@usuario_atual` é um `%NexoFoco.Contas.Usuario{}` carregado da sessão por `NexoFocoWeb.UsuarioAtual`. Sem sessão autenticada, o acesso redireciona para `/` com um aviso. Use `on_mount: NexoFocoWeb.UsuarioAtual` no `live_session` das LiveViews internas. O mesmo módulo põe em `@total_salas` o número ao lado de "Minhas salas" no menu, contado uma vez por página.

As contas, as salas e as sessões de exemplo do `seeds.exs` estão no [README](../README.md#contas-de-exemplo).

## Sala ao vivo

Cada sala aberta tem um processo próprio, `NexoFoco.SalaAoVivo` (um `GenServer`), que é a fonte de verdade da sessão. Ele guarda a fase, o ciclo, os horários de início e fim da fase, quem está pronto e as metas. Os processos são iniciados pelo `DynamicSupervisor` `NexoFoco.SalaAoVivo.Supervisor` e achados pelo código no `Registry` `NexoFoco.SalaAoVivo.Registry`, os dois na árvore da aplicação (`application.ex`). Se uma sala cai, as outras continuam. Ela não é reiniciada: o próximo `abrir/1` começa uma sala nova, no lobby.

A primeira aba que conecta em `/salas/:codigo` abre o processo da sala. Ele para no fim da sessão, depois de gravar o resultado, e a próxima aba que conectar abre a sala de novo, no lobby.

```elixir
NexoFoco.SalaAoVivo.abrir(sala)        # {:ok, pid}: inicia o processo ou devolve o que já existe
NexoFoco.SalaAoVivo.estado(codigo)     # %SalaAoVivo{} | nil (sala fechada)
NexoFoco.SalaAoVivo.inscrever(codigo)  # passa a receber os avisos da sala

# Lobby. Todos devolvem {:error, :sala_fechada} se a sala não está aberta.
NexoFoco.SalaAoVivo.marcar_pronto(codigo, usuario_id, true)  # :ok | {:error, :ja_comecou}
NexoFoco.SalaAoVivo.adicionar_meta(codigo, usuario_id, "Ler o capítulo 3")
#   {:ok, meta} | {:error, :titulo_vazio | :titulo_longo | :metas_demais}
NexoFoco.SalaAoVivo.marcar_meta(codigo, usuario_id, meta_id, true)
#   :ok | {:error, :meta_nao_encontrada}
NexoFoco.SalaAoVivo.remover_meta(codigo, usuario_id, meta_id)
#   :ok | {:error, :meta_nao_encontrada | :ja_comecou}

# Começar: só o anfitrião, com ele e todos os presentes prontos
NexoFoco.SalaAoVivo.comecar(codigo, usuario_id, presentes_ids)
#   :ok | {:error, :so_o_anfitriao | :faltam_prontos | :ja_comecou}

# Quem chega com a sessão em andamento também participa (vai para o histórico)
NexoFoco.SalaAoVivo.participar(codigo, usuario_id)  # :ok

# Sessão: :ok | {:error, :nao_esta_em_andamento | :sala_fechada}
NexoFoco.SalaAoVivo.pausar(codigo)     # pausar já pausada (ou retomar sem pausa) não muda nada
NexoFoco.SalaAoVivo.retomar(codigo)
NexoFoco.SalaAoVivo.pular(codigo, de: {:foco, 1})  # só pula se ainda for essa fase,
                                                   # senão {:error, :outra_fase}
NexoFoco.SalaAoVivo.encerrar(codigo, usuario_id)   # só o anfitrião, senão
                                                   # {:error, :so_o_anfitriao}
```

No lobby, cada pessoa escreve as metas dela e marca "Estou pronto". O processo não conhece a presença: quem chama `comecar/3` manda os `usuario_id` de quem está na sala (a `SalaLive` lê do `NexoFocoWeb.Presence` na hora do clique), e o processo confere se quem pede é o anfitrião e se todos estão prontos. Quem não está na sala não conta. As metas são de quem as escreveu: só a dona marca e remove, e a meta de outra pessoa conta como não encontrada. O título perde os espaços das pontas e vai até 150 caracteres (o limite da tabela `metas`), e cada pessoa tem até 20 metas. Com a sessão em andamento, ainda dá para adicionar e marcar metas, mas não remover nem mudar o "pronto".

As fases são `:lobby → :foco → :intervalo → :foco → ... → :concluida`. O foco do último ciclo não tem intervalo depois, e `encerrar/2` (só do anfitrião) leva a `:encerrada`. A pausa não é uma fase: o relógio para, e `pausada_em` diz desde quando. A fase troca sozinha no horário de `fase_fim`, com `Process.send_after/3`, e a seguinte começa no horário marcado, para os atrasos não se somarem.

Cada mudança chega a quem chamou `inscrever/1` como `{:sala_ao_vivo, evento, estado}`, com `evento` entre `:pronto_mudou`, `:metas_mudaram`, `:comecou`, `:pausou`, `:retomou`, `:pulou`, `:fase_mudou` e `:encerrou`. Um comando que não muda nada (marcar de novo o que já estava marcado) não avisa ninguém. Para saber se a sessão terminou, olhe `estado.fase`: o aviso do fim é o último da sala, traz o `sessao_id` da sessão gravada, e o processo para logo depois.

Um foco pulado não conta como ciclo concluído, e pular o foco do último ciclo conclui a sessão. Com `de:`, `pular/2` só pula se a sala ainda estiver na fase que a pessoa viu: duas pessoas que clicam em "Pular fase" ao mesmo tempo pulam uma fase só, e um clique que chega depois de o tempo acabar não pula a fase seguinte. Os números do resumo (`iniciada_em`, `encerrada_em`, `ciclos_concluidos`, `fases_puladas` e `foco_segundos`) ficam no estado.

### Fim da sessão

A sessão termina quando o tempo do último foco acaba, quando alguém pula esse foco ou quando o anfitrião encerra. Nesse momento, o próprio processo grava o resultado com `Sessoes.registrar_sessao/2`, avisa todo mundo com o id da sessão gravada (`sessao_id`) e para. Quem grava é o processo, e não uma aba, porque só ele sabe quando a sessão acaba: o último foco pode terminar sem ninguém clicar, até com todas as abas fechadas, e uma aba só não pode ser a responsável.

Vão para o histórico os participantes: quem estava na sala no começo (os presentes que a `SalaLive` manda em `comecar/3`) e quem chegou com a sessão em andamento (cada aba chama `participar/2` ao conectar). As metas gravadas são as dessas pessoas; a meta de quem escreveu no lobby e saiu antes do começo fica de fora. Se não der para gravar, o processo registra o erro no log, avisa com `sessao_id: nil` e para do mesmo jeito.

A `SalaLive` trata esse último aviso: cada aba vai para `/historico/:id` (com `redirect`, porque o resumo é uma página de controller), com uma mensagem flash de sessão concluída ou encerrada. Sem `sessao_id`, vai para `/historico` com o aviso de que não deu para salvar. Como o processo parou, quem abrir a sala depois cai num lobby novo.

Nos testes do processo, a opção `gravar:` de `start_link/1` troca `Sessoes.registrar_sessao/2` por uma função que não usa o banco. Nos testes da `SalaLive`, o processo grava de verdade: como ele roda no `DynamicSupervisor` da aplicação, fora do teste, o teste libera a conexão dele com `Ecto.Adapters.SQL.Sandbox.allow/3`.

### Presença

Quem está em cada sala vem do `NexoFocoWeb.Presence` (`Phoenix.Presence`, na árvore da aplicação). Cada aba conectada em `/salas/:codigo` chama `Presence.entrar/2` e fica presente enquanto o processo da LiveView existir: fechar a aba, ir para outra página ou perder a conexão tira a pessoa da sala sozinho. A chave é o id do usuário, então a mesma pessoa em duas abas aparece uma vez só.

```elixir
NexoFocoWeb.Presence.inscrever(codigo)         # passa a receber as entradas e saídas
NexoFocoWeb.Presence.entrar(codigo, usuario)   # marca quem chamou como presente
NexoFocoWeb.Presence.presentes(codigo)         # %{id => %{id, nome, cor}}
```

Cada entrada ou saída chega como `%Phoenix.Socket.Broadcast{event: "presence_diff"}`, no tópico `"presenca:CODIGO"`. A `SalaLive` lê a lista de novo a cada aviso e redesenha os participantes do lobby e da sessão ao vivo, com o anfitrião primeiro.

### A sala na página

Metas, "Estou pronto", o começo da sessão, pausar, retomar, pular e encerrar passam pelo processo da sala. A `SalaLive` abre o processo e se inscreve nele ao conectar. Cada clique vira um comando para o processo, e a aba não muda nada sozinha: o processo avisa todas as abas, inclusive a que clicou, e cada uma se redesenha com o estado novo (`@estado`). Quando o anfitrião começa, todas trocam o lobby pela sessão ao vivo juntas, e uma pausa ou um pulo vale para todos. Um comando recusado aparece como mensagem flash, ou embaixo do campo, no caso das metas.

### Relógio

O painel do relógio (fase, ciclo, bolinhas dos ciclos e botões) é desenhado pelo servidor. Só a contagem, o número e o anel, anda no navegador, pelo hook `.Contagem`, que fica no próprio `sala_live.html.heex` (um hook colocado, empacotado no `app.js` pelo esbuild). O servidor manda o tempo nos `data-*` do elemento `#contagem`:

| Atributo | O que é |
| --- | --- |
| `data-fim` | O horário de fim da fase no processo, em milissegundos. Muda quando a fase troca, pausa ou volta. |
| `data-restante` | Quantos milissegundos faltam, calculado quando o estado chegou. |
| `data-duracao` | Quanto a fase dura, para o anel. |
| `data-pausada` | Se o relógio está parado. |

O hook marca o fim no relógio do navegador (agora + `data-restante`) e conta para baixo até lá. Ele só sincroniza de novo quando `data-fim` ou `data-pausada` mudam, porque a LiveView chama `updated()` a cada atualização da página, mesmo quando o tempo não mudou. Contar a partir do que falta, e não do horário do servidor, evita erro quando o relógio do computador está adiantado ou atrasado.

Quem troca a fase é o processo, no horário de `fase_fim`, e a troca chega a todas as abas pelo aviso dele. Como a aba lê o tempo do processo ao montar, recarregar a página ou reconectar volta ao tempo certo; a primeira carga (HTTP) já vem com o tempo calculado.

### Scripts da sala

O quadro "Atividade", as janelas de confirmação e o campo da meta ficam com o `sala.js`. Para as atualizações da LiveView não desfazerem o que um script muda, essas partes do HTML têm `phx-update="ignore"` (e um `id`), assim como o número e o anel da contagem. Ao mexer em outra parte da página por um script, faça o mesmo. O servidor avisa o `sala.js` com `push_event`, que chega como evento `phx:...` na janela:

| Evento | Quando | O que o `sala.js` faz |
| --- | --- | --- |
| `phx:atividade` | A sessão começou, pausou, voltou, pulou ou trocou de fase, ou alguém concluiu uma meta. | Põe o texto (`detail.texto`) no quadro "Atividade", com há quanto tempo a sessão começou (`detail.momento`). |
| `phx:meta_adicionada` | A meta que a pessoa escreveu entrou na sala. | Limpa o campo, que a LiveView não muda enquanto está com o foco. |

"Pular fase" e "Encerrar sessão" abrem a janela de confirmação, e o botão de lá manda o comando (`phx-click="pular"` ou `"encerrar"`). "Encerrar sessão" e a janela dela só aparecem para o anfitrião. O quadro "Atividade" fica só no navegador: recarregar a página o esvazia. O `sala.js` roda uma vez, na primeira carga da página; todos os links para a sala carregam a página inteira.

## Layouts

- `components/layouts/root.html.heex` tem o `<head>` comum a todas as páginas. O título da aba vem do `page_title` que o controller passa no `render`.
- `Layouts.app`, em `components/layouts.ex`, é a casca das páginas internas: barra lateral, topo, janela de ajuda e scripts. A tela de acesso não usa essa casca. Cada template começa assim:

```heex
<Layouts.app
  flash={@flash}
  usuario_atual={@usuario_atual}
  total_salas={@total_salas}
  ativo={:salas}
  script="sala.js"
>
  ...conteúdo da página...
  <:janelas>...janelas (modais) próprias da página...</:janelas>
</Layouts.app>
```

- `ativo` diz qual item do menu fica marcado: `:dashboard`, `:salas`, `:historico`, `:estatisticas` ou `:configuracoes`.
- `script` é o arquivo da página em `priv/static/js/`. A casca carrega o `comum.js` antes dele, porque os scripts das páginas usam funções do `comum.js`.
- `usuario_atual` fornece o nome, as iniciais e a cor do avatar da barra lateral e do topo. As mensagens flash aparecem acima do conteúdo, com o estilo `.notice`.
- `total_salas` é o número ao lado de "Minhas salas". Com `nil` ou zero, o número não aparece.
- As páginas de erro (404, 500 e outras) não usam o `Layouts.app`: o Phoenix as desenha sem layout, então `error_html/erro.html.heex` é um documento HTML completo, com o mesmo CSS do site. Em desenvolvimento, o Phoenix mostra no lugar delas a página de depuração; para ver as páginas de erro, use os testes de `error_html_test.exs`.

## Testes

```bash
mix test                                                  # todos
mix test test/nexofoco_web/controllers/sala_controller_test.exs   # um arquivo
mix test test/nexofoco_web/controllers/sala_controller_test.exs:30 # o teste da linha 30
mix precommit    # antes de cada commit: compila tratando aviso como erro, formata e testa
```

Há um arquivo de teste por contexto em `test/nexofoco/`, um por controller em `test/nexofoco_web/controllers/` e um por LiveView em `test/nexofoco_web/live/`, com um `describe` por função ou por rota. Os testes das páginas procuram elementos-chave, como o `id` de um formulário ou o item ativo do menu, e não textos longos que mudam com facilidade.

Para criar dados nos testes, use as fixtures de `test/support/fixtures/`: `usuario_fixture/1`, `sala_fixture/1` (aceita `anfitriao:` e um `codigo:` fixo) e `sessao_fixture/2`. Cada teste roda numa transação que é desfeita no fim, então um teste não vê os dados de outro.

| Arquivo | O que verifica |
| --- | --- |
| `contas_test.exs` | Cadastro, autenticação, consulta de usuários e validações do perfil. |
| `salas_test.exs` | Criar sala (código sorteado, limites do formulário), buscar pelo código e listar as salas de alguém, com o anfitrião e quem estudou em cada sessão. |
| `sessoes_test.exs` | Gravar uma sessão com participantes e metas (tudo ou nada), o histórico de alguém, o resumo (só para quem participou) e as consultas das estatísticas: totais, metas, foco nos últimos 7 dias (dias do calendário), por tema e por sala, só com as sessões da pessoa. |
| `sala_ao_vivo_test.exs` | O processo da sala: um por código; o lobby (só o anfitrião começa, e só com todos os presentes prontos; marcar "pronto"; adicionar, marcar e remover metas, só as próprias e com os limites do título); as trocas de fase pelo horário, pausar, retomar, pular (uma fase só, quando dois pedem ao mesmo tempo) e encerrar (só o anfitrião); o fim da sessão (o resultado gravado com os participantes e as metas deles, o aviso com o id da sessão, o processo que para, a falha ao gravar e a sala que abre de novo no lobby); e que derrubar uma sala não afeta as outras. Não usa o banco (grava com uma função de teste), e um minuto da sala dura 60 ms. |
| `usuario_atual_test.exs` | Identidade da sessão e redirecionamento nas páginas internas e no `on_mount`. |
| `acesso_controller_test.exs` | Tela de acesso, cadastro, login e encerramento da sessão. |
| `dashboard_controller_test.exs` | O menu marca "Visão geral", a saudação usa o primeiro nome, as três salas mais recentes (ou o aviso de que elas aparecem ali), o formulário "Entrar com código" envia `POST /entrar`, as três sessões mais recentes levam ao resumo, e os cartões e o gráfico da semana vêm das sessões da pessoa. |
| `sala_controller_test.exs` | As telas de salas e o `comum.js` antes do script da página; o número de salas no menu; Minhas salas (o estado vazio, só as salas da pessoa, a sala com sessão em andamento em "Em sessão", a sala com sessão gravada em "Concluída", mesmo com o lobby aberto e vazio, e em "No lobby" quando alguém espera nele); criar sala (grava com o anfitrião e abre pelo código, ou volta com os erros). |
| `entrada_controller_test.exs` | Entrar por código: o formulário envia `POST /entrar`, o código certo abre a sala (aceita minúsculas e espaços) e o errado volta com o aviso. |
| `sala_live_test.exs` | A sala vinda do banco pelo código, com as janelas de confirmação (slot `<:janelas>`); código inexistente e acesso sem login; a presença: quem entra e quem sai aparece para quem está na sala, e a mesma pessoa em duas abas conta uma vez; o lobby em duas abas: "Estou pronto", metas e o começo da sessão aparecem para todos, só o anfitrião começa e ninguém mexe na meta de outra pessoa; o relógio: as duas abas recebem o mesmo fim de fase, pausar e pular valem para todos, a troca pelo horário chega a todos e recarregar no meio do foco sem reiniciar; o fim da sessão: encerrar (só o anfitrião) ou concluir os ciclos grava a sessão e leva todos ao resumo, inclusive quem chegou no meio; os avisos para o `sala.js`; e as partes que os scripts mudam com `phx-update="ignore"`. |
| `sala_html_test.exs` | As mensagens de erro do formulário de criar sala, montadas a partir do changeset; a situação da sala pelo processo ao vivo, por quem está no lobby e pelas sessões gravadas; quem estuda na sala; e o cartão da sala, renderizado sem banco. |
| `sessao_controller_test.exs` | O histórico só com as sessões da pessoa (ou o estado vazio), o resumo com duração, ciclos, metas e participantes, e o 404 de sessão inexistente ou de que a pessoa não participou. |
| `sessao_html_test.exs` | As funções de formatação do `SessaoHTML` (o período do histórico em dias do calendário) e os componentes da linha de sessão e da meta, renderizados sem banco. |
| `estatistica_controller_test.exs` | O menu marca "Estatísticas", a página não carrega script próprio, os números vêm só das sessões da pessoa, e quem não tem sessões vê zeros e os avisos. |
| `estatistica_html_test.exs` | As contas e os textos do `EstatisticaHTML` (taxa, porcentagens, altura das barras, dias da semana) e os componentes dos cartões e do gráfico, renderizados sem banco. |
| `configuracao_controller_test.exs` | Exibição e atualização do perfil, confirmação e erros do formulário. |
| `error_html_test.exs` | As páginas de erro em português: o título de cada código (400, 403, 404, 500 e os outros), o CSS do site, o link de volta e o 404 de uma rota que não existe. |
| `error_json_test.exs` | As respostas de erro em JSON, geradas pelo Phoenix. |

Quando criar uma tela nova, siga esta ordem: rota no `router.ex`, ação no controller do recurso, template em `<recurso>_html/` e um teste no arquivo de teste do controller.

## Testes no navegador

Os comandos para instalar e rodar o Playwright estão no [README](../README.md#testes-no-navegador). Os testes ficam em `e2e/tests/fluxo.spec.js`.

O Playwright usa `http://127.0.0.1:4000`. Para outra porta, defina `E2E_BASE_URL` com a URL do servidor. Os testes criam contas e salas no banco usado pelo servidor, então rode em uma base de desenvolvimento ou de teste.

O fluxo de duas pessoas passa pela criação de sala (#9), pela entrada por código (#10), pela sala ao vivo (#15 a #17) e pela gravação do resumo (#18): o anfitrião encerra a sessão e as duas pessoas chegam ao mesmo resumo. Para rodar só o teste de cadastro, use `npx playwright test -g "cria uma conta"`.
