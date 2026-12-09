# NexoFoco

Salas de estudo colaborativo com ciclos de foco e pausa sincronizados em tempo real.

O grupo entra na mesma sala por um código, cada pessoa define as suas metas e todos estudam no mesmo relógio. A fase, o ciclo e o tempo restante vêm do servidor e são iguais para todo mundo, inclusive para quem recarrega a página no meio do foco. No fim, a sessão vai para o histórico e para as estatísticas de cada participante.

Projeto acadêmico da disciplina **INF321**. O tema foi definido na entrega F0, e o front-end da F1 foi feito primeiro, como páginas estáticas. Na F2, essas páginas passaram a ser servidas por uma aplicação **Elixir/Phoenix** com banco **PostgreSQL**. A versão estática continua em `frontend/`, só como referência.

## Sumário

- [O problema](#o-problema)
- [Funcionalidades](#funcionalidades)
- [Telas](#telas)
- [Tecnologias](#tecnologias)
- [Como o back-end atende à entrega F2](#como-o-back-end-atende-à-entrega-f2)
- [Instalação](#instalação)
- [Execução](#execução)
- [Usar em duas máquinas](#usar-em-duas-máquinas)
- [Testes](#testes)
- [Estrutura do projeto](#estrutura-do-projeto)
- [Limitações conhecidas](#limitações-conhecidas)
- [Equipe](#equipe)

## O problema

Grupos que estudam a distância costumam depender de cronômetros individuais e de mensagens dispersas. Fica difícil saber quem está presente, em que fase a sessão está e como as metas de cada um estão avançando.

No NexoFoco, o grupo compartilha o mesmo ciclo de foco e pausa. O servidor é a fonte de verdade do relógio e do estado da sala: quem entra ou se reconecta recebe a fase, o ciclo e o tempo restante corretos.

O público principal são estudantes do ensino médio, técnico e superior, além de grupos de preparação para concursos, monitorias e outras equipes de estudo remoto.

## Funcionalidades

- **Cadastro e login**, com a senha guardada só como hash. O login vale por 30 dias, mesmo fechando o navegador, até a pessoa clicar em Sair. Quem já está logado e abre o site vai direto para a visão geral.
- **Visão geral (dashboard):** as salas e as sessões mais recentes, os números da semana e o atalho para entrar com um código.
- **Criar sala:** nome, tema, tempo de foco e de intervalo e número de ciclos. O código de convite é sorteado pelo servidor.
- **Entrar por código**, com o código digitado em maiúsculas ou minúsculas.
- **Lobby:** quem está na sala, as metas de cada pessoa e quem está pronto. Só o anfitrião começa, e só quando todos estão prontos.
- **Sessão sincronizada:** a mesma fase, o mesmo ciclo e o mesmo tempo para todos. Pausar, retomar e pular valem para o grupo, e só o anfitrião encerra.
- **Avisos de fim de fase:** quando o foco ou o intervalo acaba, a sala toca um som e, se a pessoa estiver em outra aba ou em outro programa, mostra uma notificação. O título da aba mostra o tempo que falta.
- **Presença em tempo real:** entradas e saídas aparecem sem recarregar a página.
- **Metas:** cada pessoa marca as suas durante a sessão, e o grupo acompanha o progresso.
- **Recuperação de conexão:** recarregar a página ou perder a conexão volta ao tempo certo, sem reiniciar o cronômetro.
- **Resumo e histórico:** duração, ciclos, metas e participantes de cada sessão.
- **Estatísticas:** tempo de foco, sessões, metas concluídas, foco na semana, por tema e por sala.
- **Configurações:** nome e cor do avatar.
- **Isolamento de falhas:** cada sala ao vivo é um processo separado. Se uma falha, as outras continuam.

## Telas

| Tela | Endereço | O que faz |
| --- | --- | --- |
| Acesso | `/` | Criar uma conta ou entrar. |
| Visão geral | `/dashboard` | Salas e sessões recentes, números da semana e "Entrar com código". |
| Minhas salas | `/salas` | As salas que a pessoa criou ou em que estudou, com busca e filtros. |
| Criar sala | `/salas/nova` | Configura a sala e gera o código de convite. |
| Entrar com código | `/entrar` | Leva à sala pelo código. |
| Sala | `/salas/:codigo` | O lobby e, depois do começo, a sessão ao vivo. |
| Histórico | `/historico` | As sessões de que a pessoa participou. |
| Resumo | `/historico/:id` | Duração, ciclos, metas e participantes de uma sessão. |
| Estatísticas | `/estatisticas` | Os números de todas as sessões da pessoa. |
| Configurações | `/configuracoes` | Nome e cor do avatar. |

**Fluxo principal:** acesso → visão geral → criar sala ou entrar por código → lobby → sessão sincronizada → resumo e histórico.

## Tecnologias

| Camada | Tecnologia | Uso no projeto |
| --- | --- | --- |
| Linguagem e framework | Elixir e Phoenix 1.8 | Rotas, controllers, templates HEEx e regras do sistema. |
| Tempo real | Phoenix LiveView, PubSub e Presence | A sala ao vivo, os avisos entre as abas e quem está presente. |
| Concorrência | GenServer, Registry e DynamicSupervisor | Um processo por sala ao vivo, achado pelo código e supervisionado. |
| Banco de dados | Ecto e PostgreSQL | Usuários, salas, sessões, participantes e metas. |
| Senhas | Pbkdf2 (`pbkdf2_elixir`) | Hash das senhas. |
| Interface | HTML, CSS e JavaScript | O visual do front-end da F1, com um script pequeno por página. |
| Testes | ExUnit e Playwright | Regras e páginas, e o fluxo completo com duas pessoas no navegador. |

## Como o back-end atende à entrega F2

1. **API e mecanismo de comunicação.** As páginas usam rotas HTTP com formulários HTML (GET, POST, PUT e DELETE, todos com token CSRF) para a conta, as salas, a entrada por código e o perfil. A sala ao vivo usa Phoenix LiveView sobre WebSocket, e o Phoenix PubSub leva cada mudança a todas as abas abertas na sala.
   *Onde:* `lib/nexofoco_web/router.ex`, `lib/nexofoco_web/controllers/` e `lib/nexofoco_web/live/sala_live.ex`.

2. **Regras de negócio.** Ficam nos contextos `Contas`, `Salas` e `Sessoes` e no processo `SalaAoVivo`, a fonte de verdade de cada sala:
   - só o anfitrião começa a sessão, e só com todos os presentes prontos;
   - só o anfitrião encerra a sessão;
   - as fases trocam sozinhas, no horário marcado pelo servidor;
   - duas pessoas que clicam em "Pular fase" ao mesmo tempo pulam uma fase só;
   - cada pessoa só mexe nas próprias metas;
   - no fim, o próprio processo da sala grava o resultado, mesmo que ninguém esteja com a página aberta.

   *Onde:* `lib/nexofoco/`.

3. **Persistência.** PostgreSQL, com cinco tabelas criadas por migrations: `usuarios`, `salas`, `sessoes`, `participacoes` e `metas`. O `seeds.exs` cria dados de exemplo.
   *Onde:* `priv/repo/migrations/` e `priv/repo/seeds.exs`.

4. **Integração com o banco.** Feita com o Ecto (`NexoFoco.Repo`). Controllers e LiveViews não acessam o banco direto: chamam as funções dos contextos. Cada sessão é gravada junto com os participantes e as metas numa transação (tudo ou nada). O próprio banco garante o e-mail e o código de sala únicos e as chaves estrangeiras.
   *Onde:* `lib/nexofoco/contas.ex`, `lib/nexofoco/salas.ex` e `lib/nexofoco/sessoes.ex`.

5. **Validação das informações recebidas.** Tudo é validado no servidor, com mensagens em português: os changesets do Ecto validam as contas e as salas, e o processo da sala valida as metas. Nos formulários, cada erro aparece ao lado do seu campo.
   - e-mail com formato válido e ainda não cadastrado;
   - senha de pelo menos 8 caracteres;
   - nome da sala com até 70 caracteres e tema da lista;
   - foco de 1 a 120 minutos, intervalo de 1 a 30 e de 1 a 8 ciclos;
   - cor do avatar da lista;
   - metas não vazias, com até 150 caracteres, e até 20 por pessoa.

   O anfitrião e o código da sala são definidos pelo servidor, nunca pelo que vem do formulário.
   *Onde:* `lib/nexofoco/contas/usuario.ex`, `lib/nexofoco/salas/sala.ex` e `lib/nexofoco/sala_ao_vivo.ex`.

6. **Tratamento de erros.**
   - Um formulário inválido volta com os erros e com o que a pessoa digitou.
   - Um código de sala inexistente volta com um aviso.
   - Um comando recusado na sala aparece como aviso, por exemplo "Só o anfitrião pode começar ou encerrar a sessão."
   - As páginas de erro (404, 500 e outras) estão em português, com o visual do site.
   - Se não der para gravar uma sessão, o erro vai para o log e os participantes são avisados.
   - Uma sala que falha não derruba as outras.

   *Onde:* `lib/nexofoco_web/controllers/error_html.ex` e `lib/nexofoco_web/live/sala_live.ex`.

7. **Autenticação e autorização.**
   - **Autenticação:** a senha é guardada só como hash Pbkdf2. O login fica numa sessão em cookie assinado, renovada ao entrar e apagada ao sair. As páginas internas e a sala exigem login (um plug nas rotas e o `on_mount` da LiveView).
   - **Autorização:** só o anfitrião começa e encerra a sessão. O histórico, o resumo e as estatísticas mostram só as sessões de que a pessoa participou: o resumo de uma sessão de outras pessoas responde 404.

   *Onde:* `lib/nexofoco_web/usuario_atual.ex`, `lib/nexofoco_web/controllers/acesso_controller.ex` e `lib/nexofoco/contas.ex`.

## Instalação

### Pré-requisitos

| Ferramenta | Versão | Para quê |
| --- | --- | --- |
| [Git](https://git-scm.com/downloads) | qualquer recente | Clonar o repositório. |
| [Elixir](https://elixir-lang.org/install.html) e Erlang/OTP | Elixir 1.19 e OTP 26, ou mais novos (testado com Elixir 1.20 e OTP 29) | Rodar o projeto. |
| [PostgreSQL](https://www.postgresql.org/download/) | testado com a versão 17 | Banco de dados. |
| [Node.js](https://nodejs.org/) | 20 ou mais novo | Só para os testes no navegador (opcional). |

### 1. Clonar o repositório

```bash
git clone https://github.com/Xklucas/nexofoco.git
cd nexofoco
```

### 2. Configurar o PostgreSQL

O projeto conecta no PostgreSQL em `localhost`, com o usuário `postgres` e a senha `postgres` (em `config/dev.exs` e `config/test.exs`). Os bancos `nexofoco_dev` e `nexofoco_test` são criados pelo próprio projeto.

Se o usuário `postgres` já tem outra senha, troque-a para `postgres`:

```bash
psql -U postgres -c "ALTER USER postgres WITH PASSWORD 'postgres';"
```

- **Linux:** se o comando pedir uma senha que você não sabe, rode como o usuário do sistema `postgres`: `sudo -u postgres psql -c "..."`.
- **Windows:** o instalador do PostgreSQL pede a senha do usuário `postgres` durante a instalação. Basta usar `postgres`.

Para conferir a conexão (a senha pedida é `postgres`):

```bash
psql -h localhost -U postgres -c "SELECT 1;"
```

Se aparecer `password authentication failed` ou `Ident authentication failed`, confira a senha e, no arquivo `pg_hba.conf` do PostgreSQL, se as conexões `host` usam autenticação por senha (`scram-sha-256` ou `md5`).

### 3. Instalar as dependências e preparar o banco

```bash
mix local.hex --force     # na primeira vez com o Elixir
mix local.rebar --force   # na primeira vez com o Elixir
mix setup
```

O `mix setup` baixa as dependências, cria o banco `nexofoco_dev`, aplica as migrations, carrega os dados de exemplo e prepara o JavaScript.

## Execução

```bash
mix phx.server
```

Abra <http://localhost:4000>. Para rodar com o terminal interativo do Elixir, use `iex -S mix phx.server`.

### Contas de exemplo

Todas têm a senha `12345678`:

| Conta | E-mail | É anfitrião da sala |
| --- | --- | --- |
| Lucas Góes | `lucas@nexofoco.test` | Revisão de Cálculo II (`NX4K7Q`) |
| Otávio Bitencourt | `otavio@nexofoco.test` | Estruturas de Dados (`ED5B9T`) |
| Mateus Dias | `mateus@nexofoco.test` | Leitura & café (`LC2W8M`) |

As três contas já têm seis sessões no histórico, dos últimos dias. Também dá para criar uma conta nova na tela de acesso.

### Comandos do banco

```bash
mix ecto.migrate                 # aplica as migrations novas depois de um git pull
mix run priv/repo/seeds.exs      # recria os dados de exemplo que faltarem
mix ecto.reset                   # apaga o banco e cria tudo de novo (pare o servidor antes)
```

Em desenvolvimento, <http://localhost:4000/dev/dashboard> abre o LiveDashboard, que mostra os processos da aplicação, inclusive o de cada sala aberta.

## Usar em duas máquinas

Para testar com duas pessoas, cada uma no seu computador, os dois precisam estar na mesma rede (o mesmo Wi-Fi, por exemplo).

1. No computador que roda o servidor, inicie-o aceitando conexões da rede. Sem o `PHX_IP`, o servidor só atende o próprio computador.

   ```bash
   PHX_IP=0.0.0.0 mix phx.server               # Linux, macOS e Git Bash
   ```

   ```powershell
   $env:PHX_IP = "0.0.0.0"; mix phx.server     # PowerShell
   ```

2. Descubra o IP desse computador na rede:
   - **Windows:** `ipconfig`, na linha "Endereço IPv4";
   - **Linux:** `hostname -I`;
   - **macOS:** `ipconfig getifaddr en0`.

3. No outro computador, abra `http://<IP>:4000`, por exemplo `http://192.168.0.10:4000`.

No Windows, na primeira vez, o firewall pergunta se o Erlang pode usar a rede: permita em redes privadas. Se a outra máquina não conseguir abrir a página, confira se a rede está marcada como privada no Windows.

O servidor de desenvolvimento mostra detalhes dos erros e o LiveDashboard. Abra-o para a rede só em redes de confiança, e pare o servidor ao terminar.

### Roteiro do teste com duas pessoas

Cada pessoa usa uma conta diferente. No mesmo computador, abra a segunda conta em outro navegador ou numa janela anônima.

1. **Pessoa A** entra (por exemplo, com `lucas@nexofoco.test`) e cria uma sala em **Nova sala**. Para o teste ser rápido, use 1 minuto de foco, 1 de intervalo e 2 ciclos. A sala abre com o código de convite.
2. **Pessoa B** entra com outra conta e digita o código em **Entrar com código**, na visão geral. Cada uma aparece no lobby da outra.
3. As duas escrevem as suas metas e marcam **Estou pronto**. A pessoa A, a anfitriã, clica em **Começar a sessão**.
4. As duas veem a mesma fase, o mesmo ciclo e o mesmo tempo. Pausar, retomar e pular valem para as duas.
5. A pessoa B recarrega a página no meio do foco: o relógio continua de onde estava.
6. A sessão termina sozinha no fim dos ciclos, ou quando a anfitriã clica em **Encerrar sessão**. As duas vão para o mesmo resumo, que também aparece no **Histórico** e nas **Estatísticas** de cada uma.

## Testes

```bash
mix test        # todos os testes; cria e usa o banco nexofoco_test
mix precommit   # antes de cada commit: compila tratando avisos como erros, formata e testa
```

Os testes ExUnit cobrem os contextos, o processo da sala ao vivo, as páginas, a sala com várias abas abertas ao mesmo tempo e as páginas de erro. O [guia de desenvolvimento](docs/desenvolvimento.md#testes) diz o que cada arquivo verifica.

### Testes no navegador

Os testes do Playwright criam uma conta e fazem o fluxo completo com duas pessoas, do lobby ao resumo. Com o servidor rodando (`mix phx.server`) em um terminal, rode em outro:

```bash
cd e2e
npm ci
npx playwright install chromium
npx playwright test
```

Os testes criam contas e salas no banco que o servidor usa, então rode-os numa base de desenvolvimento.

## Estrutura do projeto

```text
nexofoco/
├── lib/nexofoco/        # regras do sistema: contextos, schemas e a sala ao vivo
├── lib/nexofoco_web/    # interface: rotas, controllers, templates e a LiveView da sala
├── priv/repo/           # migrations e dados de exemplo
├── priv/static/         # CSS, JavaScript e imagens
├── config/              # configuração de cada ambiente
├── test/                # testes ExUnit
├── e2e/                 # testes no navegador (Playwright)
├── docs/                # guia de desenvolvimento
└── frontend/            # front-end estático da F1, só como referência
```

O [guia de desenvolvimento](docs/desenvolvimento.md) tem as rotas, o contrato das funções dos contextos, o funcionamento da sala ao vivo, os layouts e o que cada teste verifica.

## Limitações conhecidas

- Os horários aparecem em UTC, como estão no banco.
- O estado da sessão em andamento fica na memória do servidor. Se o servidor reiniciar no meio de uma sessão, ela se perde; só as sessões terminadas são gravadas.
- O processo de uma sala só para no fim de uma sessão. Uma sala que fica no lobby, ou uma sessão pausada que todos abandonam, continua aberta até o servidor reiniciar.
- O quadro "Atividade" da sala fica só no navegador de cada pessoa: recarregar a página o esvazia.
- Os navegadores só deixam a sala tocar som depois de a pessoa clicar ou apertar uma tecla nela. Quem recarrega a página precisa interagir de novo. As notificações só aparecem para quem aceitou a permissão que o navegador pede na primeira interação.
- Numa aba que está em segundo plano há mais de 5 minutos, o navegador pode atualizar o tempo do título só uma vez por minuto. O aviso de fim de fase não atrasa, porque vem do servidor.
- Não há recuperação de senha nem confirmação de e-mail.
- O projeto está configurado para rodar em desenvolvimento; não foi publicado em produção.
- Chamadas de áudio e vídeo, chat, aplicativo móvel e integrações externas ficam fora do escopo.

## Equipe

- Otávio Silva Bitencourt
- Mateus José Dias
- Lucas Carvalho de Góes
