defmodule NexoFocoWeb.Presence do
  @moduledoc """
  Quem está em cada sala, com `Phoenix.Presence`.

  Cada aba aberta na sala (`NexoFocoWeb.SalaLive`) chama `entrar/2` e fica presente
  enquanto o processo dela existir. Fechar a aba, ir para outra página ou perder a
  conexão tira a pessoa da sala sozinho, sem nenhuma chamada de "sair".

  A chave da presença é o id do usuário. Assim, a mesma pessoa em duas abas aparece
  uma vez só, e continua na sala enquanto uma das abas estiver aberta.

  Cada entrada ou saída chega a quem chamou `inscrever/1` como um
  `%Phoenix.Socket.Broadcast{event: "presence_diff"}`.
  """
  use Phoenix.Presence, otp_app: :nexofoco, pubsub_server: NexoFoco.PubSub

  alias NexoFoco.Contas.Usuario

  @doc "O tópico do PubSub com as entradas e saídas da sala `codigo`."
  def topico(codigo), do: "presenca:" <> codigo

  @doc "Passa a receber as entradas e saídas da sala `codigo`."
  def inscrever(codigo), do: Phoenix.PubSub.subscribe(NexoFoco.PubSub, topico(codigo))

  @doc """
  Marca `usuario` como presente na sala `codigo`, ligado ao processo que chamou
  (a LiveView da aba). A presença termina junto com esse processo.
  """
  def entrar(codigo, %Usuario{} = usuario) do
    track(self(), topico(codigo), to_string(usuario.id), pessoa(usuario))
  end

  @doc """
  Quem está na sala `codigo` agora: um mapa do id do usuário para `pessoa/1`.
  """
  def presentes(codigo) do
    for {_chave, %{metas: [dados | _outras_abas]}} <- list(topico(codigo)), into: %{} do
      {dados.id, Map.take(dados, [:id, :nome, :cor])}
    end
  end

  @doc "Os dados de `usuario` que a lista de participantes mostra."
  def pessoa(%Usuario{} = usuario), do: %{id: usuario.id, nome: usuario.nome, cor: usuario.cor}
end
