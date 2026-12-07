defmodule NexoFoco.Salas do
  @moduledoc """
  Salas de estudo: criar, achar pelo código e listar as de cada pessoa.
  """
  import Ecto.Query

  alias NexoFoco.Contas.Usuario
  alias NexoFoco.Repo
  alias NexoFoco.Salas.Sala
  alias NexoFoco.Sessoes.{Participacao, Sessao}

  # Sem I, O, 0 e 1, que se confundem na hora de digitar o código
  @alfabeto_codigo ~c"ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
  @tentativas_codigo 5

  @doc """
  Cria uma sala com `anfitriao` como dono e um código de convite novo.

  Devolve `{:ok, %Sala{}}` ou `{:error, changeset}`. Se o código sorteado já existir,
  sorteia outro (até #{@tentativas_codigo} vezes).
  """
  def criar_sala(%Usuario{} = anfitriao, attrs) do
    inserir_com_codigo_novo(anfitriao, attrs, @tentativas_codigo)
  end

  defp inserir_com_codigo_novo(anfitriao, attrs, tentativas) do
    resultado =
      %Sala{anfitriao_id: anfitriao.id, codigo: gerar_codigo()}
      |> Sala.changeset(attrs)
      |> Repo.insert()

    case resultado do
      {:error, changeset} when tentativas > 1 ->
        if Keyword.has_key?(changeset.errors, :codigo) do
          inserir_com_codigo_novo(anfitriao, attrs, tentativas - 1)
        else
          resultado
        end

      _ ->
        resultado
    end
  end

  defp gerar_codigo do
    for _ <- 1..6, into: "", do: <<Enum.random(@alfabeto_codigo)>>
  end

  @doc """
  Changeset para montar o formulário de criar sala com `to_form/1`.
  """
  def change_sala(%Sala{} = sala, attrs \\ %{}) do
    Sala.changeset(sala, attrs)
  end

  @doc """
  Acha a sala pelo código de convite, ignorando maiúsculas e espaços
  (`" nx4k 7q "` acha `NX4K7Q`). Devolve `nil` se não existir.
  """
  def buscar_por_codigo(codigo) when is_binary(codigo) do
    codigo = codigo |> String.replace(~r/\s/u, "") |> String.upcase()

    Sala
    |> Repo.get_by(codigo: codigo)
    |> Repo.preload(:anfitriao)
  end

  def buscar_por_codigo(_codigo), do: nil

  @doc """
  As salas de `usuario`: as que ele criou e as em que já estudou alguma sessão.
  Mais recentes primeiro, com o anfitrião e as sessões (com os participantes)
  carregados, para o cartão da sala mostrar quem estuda nela.
  """
  def listar_salas(%Usuario{} = usuario) do
    Repo.all(
      from sala in salas_de(usuario),
        order_by: [desc: sala.inserted_at, desc: sala.id],
        preload: [:anfitriao, sessoes: :participantes]
    )
  end

  @doc """
  Quantas salas `usuario` tem, contadas como em `listar_salas/1`. É o número ao lado
  de "Minhas salas" no menu.
  """
  def contar_salas(%Usuario{} = usuario), do: Repo.aggregate(salas_de(usuario), :count)

  # As salas que a pessoa criou ou em que já estudou alguma sessão
  defp salas_de(usuario) do
    salas_em_que_estudou =
      from s in Sessao,
        join: p in Participacao,
        on: p.sessao_id == s.id,
        where: p.usuario_id == ^usuario.id,
        select: s.sala_id

    from sala in Sala,
      where: sala.anfitriao_id == ^usuario.id or sala.id in subquery(salas_em_que_estudou)
  end
end
