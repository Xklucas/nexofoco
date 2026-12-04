# NexoFoco

Salas de estudo colaborativo com ciclos de foco e pausa sincronizados em tempo real.

Projeto acadêmico da disciplina **INF321**, definido na entrega **F0 - Definição do Tema do Sistema Web**. O front-end estático foi feito primeiro, em `frontend/`, e agora é servido por uma aplicação Phoenix na raiz do repositório. Veja [Desenvolvimento](#desenvolvimento) para rodar o projeto.

## Problema e objetivo

Grupos que estudam remotamente costumam depender de cronômetros individuais e mensagens dispersas. Isso dificulta acompanhar quem está presente, em qual fase a sessão está e como as metas de cada participante estão avançando.

O NexoFoco oferecerá um ambiente web em que o grupo compartilha o mesmo ciclo de foco e pausa. O servidor será a fonte de verdade do relógio e do estado da sala: quem entrar ou se reconectar deverá receber a fase, o ciclo e o tempo restante corretos.

O público principal é formado por estudantes do ensino médio, técnico e superior. A proposta também contempla grupos de preparação para concursos, monitorias e outras equipes de estudo a distância.

## Funcionalidades previstas

1. **Cadastro e autenticação:** criação de conta, acesso seguro e identificação dos participantes.
2. **Dashboard:** salas recentes, sessões anteriores, estatísticas básicas e atalhos para criar ou acessar salas.
3. **Criação de sala:** nome, duração do foco e do intervalo, quantidade de ciclos e geração de código de acesso.
4. **Entrada por código:** acesso à sala pelo código compartilhado pelo anfitrião.
5. **Lobby:** participantes conectados, metas individuais e indicação de quem está pronto para começar.
6. **Sessão sincronizada:** mesma fase, ciclo e tempo restante para todos os participantes.
7. **Presença em tempo real:** atualização de entradas, saídas e reconexões sem recarregar a página.
8. **Metas e progresso:** registro de metas individuais e acompanhamento durante a sessão.
9. **Recuperação de conexão:** retorno ao estado atual da sala, sem reiniciar o cronômetro.
10. **Resumo e histórico:** ciclos concluídos, metas alcançadas, participantes e duração da sessão.
11. **Estatísticas:** tempo total de foco, quantidade de sessões e resultados por usuário ou sala.
12. **Isolamento de falhas:** tratamento independente das salas para preservar as demais sessões ativas.

## Telas e fluxo principal

| Tela | Finalidade |
| --- | --- |
| Acesso | Cadastrar ou autenticar o usuário. |
| Dashboard | Consultar salas, histórico e estatísticas e acessar os fluxos principais. |
| Criar ou entrar | Configurar uma nova sala ou informar um código de acesso. |
| Lobby | Definir metas, acompanhar participantes e aguardar o início pelo anfitrião. |
| Sala ao vivo | Acompanhar fase, tempo restante, ciclo, presença, metas e progresso. |
| Resumo | Consultar duração, ciclos concluídos e metas atingidas e acessar o histórico. |

**Fluxo:** acesso → dashboard → criar sala ou entrar por código → lobby → sessão sincronizada → resumo e histórico.

## Tecnologias previstas

| Camada | Tecnologias | Papel |
| --- | --- | --- |
| Interface web | Phoenix LiveView, HTML, CSS e JavaScript | Páginas e atualização da interface sem recarregamento completo. |
| Back end | Elixir e Phoenix | Autenticação, validações, permissões e regras de negócio. |
| Tempo real | Phoenix PubSub e Presence | Eventos das sessões e presença dos participantes. |
| Concorrência | GenServer, Registry e DynamicSupervisor | Processo por sala, localização e supervisão das sessões ativas. |
| Persistência | Ecto e PostgreSQL | Usuários, salas, configurações, sessões, metas, resultados e histórico. |
| Testes | ExUnit e Playwright | Regras do sistema e fluxo principal no navegador. |
| Versionamento | Git e GitHub | Código compartilhado, revisão e registro das alterações. |

## Organização do estado

Cada sala ativa será coordenada por um processo próprio. O estado vivo manterá os horários de início e término de cada fase, o ciclo e a presença dos participantes. O tempo restante será calculado pelo servidor a partir desse estado.

Os dados que precisam sobreviver ao encerramento da sessão serão persistidos no PostgreSQL. Ao concluir a sessão, seus resultados alimentarão o resumo, o histórico e as estatísticas.

## Limites do MVP

A primeira versão será centrada nas sessões coletivas sincronizadas. Áudio, vídeo, chat completo, aplicativo móvel e integrações externas ficam fora do núcleo desta entrega.

O fluxo principal deverá permitir criar uma sala, reunir participantes, executar ciclos sincronizados, recuperar uma conexão e consultar o resumo da sessão.

## Equipe

- Otávio Silva Bitencourt
- Mateus José Dias
- Lucas Carvalho de Góes

## Desenvolvimento

### Requisitos

- Elixir 1.19 e Erlang/OTP 26 ou mais novos, com o Hex (`mix local.hex`).
- PostgreSQL rodando em `localhost`, com o usuário `postgres` e a senha `postgres`. São os valores que o `config/dev.exs` usa.

Se o seu PostgreSQL já tem outra senha para o usuário `postgres`, defina `postgres` com:

```bash
psql -U postgres -c "ALTER USER postgres WITH PASSWORD 'postgres';"
```

No Linux, se esse comando pedir uma senha que você não sabe, rode como o usuário do sistema `postgres`: `sudo -u postgres psql -c "..."`. No Windows, o instalador do PostgreSQL pede a senha do usuário `postgres` durante a instalação. Basta usar `postgres`.

Para conferir a conexão antes de rodar o projeto (a senha pedida é `postgres`):

```bash
psql -h localhost -U postgres -c "SELECT 1;"
```

Se aparecer um erro de autenticação, como `password authentication failed` ou `Ident authentication failed`, confira a senha e, no arquivo `pg_hba.conf` do PostgreSQL, se as conexões `host` usam autenticação por senha (`scram-sha-256` ou `md5`).

### Rodar

```bash
mix setup        # dependências, banco (nexofoco_dev) e esbuild
mix phx.server   # http://localhost:4000
```

Em desenvolvimento, `http://localhost:4000/dev/dashboard` abre o LiveDashboard, que mostra os processos da aplicação.

### Onde fica cada coisa

| Pasta | Conteúdo |
| --- | --- |
| `lib/nexofoco/` | O sistema: acesso ao banco (`Repo`) e, nas próximas etapas, as regras de contas, salas e sessões. |
| `lib/nexofoco_web/` | A interface web: router, controllers, templates e layouts. |
| `priv/static/` | CSS (`css/`), JavaScript (`js/`) e imagens (`images/`) servidos como arquivos. |
| `test/` | Testes ExUnit. |
| `frontend/` | A versão estática original, só como referência. O site **não** usa esses arquivos. |

As páginas são separadas **por recurso**: um controller por recurso, uma ação por tela e um template por ação, em `lib/nexofoco_web/controllers/<recurso>_html/<ação>.html.heex`.

| Rota | Controller e ação | Template | Script da página |
| --- | --- | --- | --- |
| `/` | `AcessoController.new` | `acesso_html/new` | `acesso.js` |
| `/dashboard` | `DashboardController.index` | `dashboard_html/index` | `entrar.js` |
| `/salas` | `SalaController.index` | `sala_html/index` | `salas.js` |
| `/criar` | `SalaController.new` | `sala_html/new` | `criar.js` |
| `/entrar` | `SalaController.entrar` | `sala_html/entrar` | `entrar.js` |
| `/sala` | `SalaController.show` | `sala_html/show` | `sala.js` |
| `/historico` | `SessaoController.index` | `sessao_html/index` | `historico.js` |
| `/resumo` | `SessaoController.show` | `sessao_html/show` | `resumo.js` |
| `/estatisticas` | `EstatisticaController.index` | `estatistica_html/index` | — |
| `/configuracoes` | `ConfiguracaoController.edit` | `configuracao_html/edit` | `configuracoes.js` |

"Sessão" no código é sempre a sessão de estudo. O login fica com o `AcessoController`.

As URLs ainda são as mesmas da versão estática (`/sala?codigo=NX4K7Q`), porque os scripts leem os dados da query string. Elas passam para o formato REST (`/salas/:codigo`) quando cada recurso começar a usar o banco.

### Layouts

- `components/layouts/root.html.heex` tem o `<head>` comum a todas as páginas. O título da aba vem do `page_title` que o controller passa no `render`.
- `Layouts.app`, em `components/layouts.ex`, é a casca das páginas internas: barra lateral, topo, janela de ajuda e scripts. A tela de acesso não usa essa casca. Cada template começa assim:

```heex
<Layouts.app flash={@flash} ativo={:salas} script="sala.js">
  ...conteúdo da página...
  <:janelas>...janelas (modais) próprias da página...</:janelas>
</Layouts.app>
```

- `ativo` diz qual item do menu fica marcado: `:dashboard`, `:salas`, `:historico`, `:estatisticas` ou `:configuracoes`.
- `script` é o arquivo da página em `priv/static/js/`. A casca carrega o `comum.js` antes dele, porque os scripts das páginas usam funções do `comum.js`.

### Testes

```bash
mix test                                                  # todos
mix test test/nexofoco_web/controllers/sala_controller_test.exs   # um arquivo
mix test test/nexofoco_web/controllers/sala_controller_test.exs:30 # o teste da linha 30
mix precommit    # antes de cada commit: compila tratando aviso como erro, formata e testa
```

Há um arquivo de teste por controller em `test/nexofoco_web/controllers/` e um `describe` por rota. Os testes procuram elementos-chave da página, como o `id` de um formulário ou o item ativo do menu, e não textos longos que mudam com facilidade.

| Arquivo | O que verifica |
| --- | --- |
| `acesso_controller_test.exs` | A tela de acesso abre com o título padrão e sem a barra lateral. |
| `dashboard_controller_test.exs` | O menu marca "Visão geral", e o `comum.js` carrega antes do script da página. |
| `sala_controller_test.exs` | As quatro telas de salas e, na sala, as janelas de confirmação (slot `<:janelas>`). |
| `sessao_controller_test.exs` | Histórico com o menu certo e o resumo da sessão. |
| `estatistica_controller_test.exs` | O menu marca "Estatísticas", e a página não carrega script próprio. |
| `configuracao_controller_test.exs` | O formulário do perfil, com "Configurações" marcado no menu. |
| `error_html_test.exs`, `error_json_test.exs` | As páginas de erro, geradas pelo Phoenix. |

Quando criar uma tela nova, siga esta ordem: rota no `router.ex`, ação no controller do recurso, template em `<recurso>_html/` e um teste no arquivo de teste do controller.

### O que ainda é simulado

- Os dados das páginas ainda estão escritos nos templates: o usuário "Lucas Góes", as salas de exemplo e as estatísticas. Eles vão passar a vir do banco.
- O botão **Entrar** da tela de acesso ainda não funciona, porque faz um POST que só existirá na etapa de autenticação. Use **Explorar demonstração**.
- A sala e o cronômetro rodam só no navegador, pelo `sala.js`. A sincronização entre participantes depende do back-end em tempo real.
