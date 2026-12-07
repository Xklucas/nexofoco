defmodule NexoFoco.Sessoes do
  @moduledoc """
  Sessões de estudo que já terminaram: gravar o resultado e consultar o histórico
  e as estatísticas.
  """
  import Ecto.Query

  alias NexoFoco.Contas.Usuario
  alias NexoFoco.Repo
  alias NexoFoco.Salas.Sala
  alias NexoFoco.Sessoes.{Meta, Participacao, Sessao}

  @doc """
  Grava o resultado de uma sessão da `sala`, com os participantes e as metas.

  `resultado` é um mapa com as chaves:

      %{
        iniciada_em: ~U[2026-12-04 18:00:00Z],
        encerrada_em: ~U[2026-12-04 19:55:00Z],
        motivo: "concluida",              # ou "encerrada"
        ciclos_concluidos: 4,
        fases_puladas: 0,
        foco_segundos: 6000,
        participantes: [usuario_id, ...],
        metas: [%{usuario_id: 1, titulo: "Resolver exercícios", concluida: true}, ...]
      }

  Grava tudo ou nada (uma transação). Devolve `{:ok, %Sessao{}}`, com participantes
  e metas carregados, ou `{:error, changeset}`.
  """
  def registrar_sessao(%Sala{} = sala, resultado) do
    Repo.transact(fn ->
      with {:ok, sessao} <- inserir_sessao(sala, resultado),
           :ok <- inserir_participantes(sessao, Map.get(resultado, :participantes, [])),
           :ok <- inserir_metas(sessao, Map.get(resultado, :metas, [])) do
        {:ok, Repo.preload(sessao, [:sala, :participantes, metas: :usuario])}
      end
    end)
  end

  defp inserir_sessao(sala, resultado) do
    %Sessao{sala_id: sala.id, ciclos_planejados: sala.ciclos}
    |> Sessao.changeset(resultado)
    |> Repo.insert()
  end

  defp inserir_participantes(sessao, usuario_ids) do
    agora = DateTime.utc_now(:second)

    linhas =
      for id <- Enum.uniq(usuario_ids) do
        %{sessao_id: sessao.id, usuario_id: id, inserted_at: agora, updated_at: agora}
      end

    Repo.insert_all(Participacao, linhas)
    :ok
  end

  defp inserir_metas(sessao, metas) do
    Enum.reduce_while(metas, :ok, fn meta, :ok ->
      resultado =
        %Meta{sessao_id: sessao.id, usuario_id: meta.usuario_id}
        |> Meta.changeset(meta)
        |> Repo.insert()

      case resultado do
        {:ok, _meta} -> {:cont, :ok}
        {:error, changeset} -> {:halt, {:error, changeset}}
      end
    end)
  end

  @doc """
  As sessões de que `usuario` participou, da mais recente para a mais antiga,
  com a sala e as metas (de todos) carregadas.
  """
  def listar_sessoes(%Usuario{} = usuario) do
    Repo.all(
      from s in sessoes_de(usuario),
        order_by: [desc: s.iniciada_em, desc: s.id],
        preload: [:sala, :metas]
    )
  end

  # As sessões de que `usuario` participou. O histórico e as estatísticas partem
  # desta consulta e acrescentam a ordem, o filtro ou as somas de cada um.
  defp sessoes_de(usuario) do
    from s in Sessao,
      join: p in Participacao,
      on: p.sessao_id == s.id and p.usuario_id == ^usuario.id
  end

  @doc """
  Uma sessão de que `usuario` participou, pelo id, com a sala, os participantes e as
  metas (cada uma com o seu dono).

  Levanta `Ecto.NoResultsError` se a sessão não existir ou se a pessoa não participou
  dela, e o Phoenix responde 404. Para quem não estava na sessão, é como se ela não
  existisse: um 403 contaria que existe uma sessão com esse id.
  """
  def buscar_sessao!(%Usuario{} = usuario, id) do
    usuario
    |> sessoes_de()
    |> where([s], s.id == ^id)
    |> Repo.one!()
    |> Repo.preload([:sala, :participantes, metas: :usuario])
  end

  # ---- Estatísticas ----
  # Todas contam só as sessões de que a pessoa participou. Quem participa de uma
  # sessão fez o foco dela inteiro (`foco_segundos`).

  @doc """
  Quantas sessões `usuario` fez e o tempo total de foco delas:
  `%{sessoes: 6, foco_segundos: 35100}`.
  """
  def totais(%Usuario{} = usuario) do
    {sessoes, foco_segundos} =
      Repo.one(from s in sessoes_de(usuario), select: {count(s.id), sum(s.foco_segundos)})

    # Sem nenhuma sessão, o sum do SQL devolve nil
    %{sessoes: sessoes, foco_segundos: foco_segundos || 0}
  end

  @doc """
  As metas de `usuario`, em todas as sessões: `%{concluidas: 10, total: 12}`.
  """
  def contar_metas(%Usuario{} = usuario) do
    metas = from m in Meta, where: m.usuario_id == ^usuario.id

    %{
      concluidas: Repo.one(from m in metas, where: m.concluida, select: count(m.id)),
      total: Repo.one(from m in metas, select: count(m.id))
    }
  end

  @doc """
  O foco de `usuario` em cada um dos últimos 7 dias, de 6 dias atrás até hoje:
  `[{~D[2026-11-30], 0}, ..., {~D[2026-12-06], 3000}]`.

  Cada sessão conta no dia em que começou. Os dias são os do calendário em UTC,
  como os horários do histórico.
  """
  def foco_por_dia(%Usuario{} = usuario) do
    hoje = Date.utc_today()
    primeiro_dia = Date.add(hoje, -6)
    inicio = DateTime.new!(primeiro_dia, ~T[00:00:00], "Etc/UTC")

    # fragment: o "::date" do PostgreSQL, que tira a hora e deixa só o dia
    foco_de_cada_dia =
      Repo.all(
        from s in sessoes_de(usuario),
          where: s.iniciada_em >= ^inicio,
          group_by: fragment("?::date", s.iniciada_em),
          select: {fragment("?::date", s.iniciada_em), sum(s.foco_segundos)}
      )
      |> Map.new()

    # Os dias sem sessão também aparecem, com 0
    for dia <- Date.range(primeiro_dia, hoje) do
      {dia, Map.get(foco_de_cada_dia, dia, 0)}
    end
  end

  @doc """
  O foco de `usuario` em cada tema de sala, do maior para o menor:
  `[{"Computação", 18000}, {"Matemática", 9000}]`.
  """
  def foco_por_tema(%Usuario{} = usuario) do
    Repo.all(
      from s in sessoes_de(usuario),
        join: sala in assoc(s, :sala),
        group_by: sala.tema,
        order_by: [desc: sum(s.foco_segundos), asc: sala.tema],
        select: {sala.tema, sum(s.foco_segundos)}
    )
  end

  @doc """
  O foco de `usuario` em cada sala e quantas sessões fez nela, do maior foco para
  o menor: `[{%Sala{}, 18000, 2}, ...]`.
  """
  def foco_por_sala(%Usuario{} = usuario) do
    Repo.all(
      from s in sessoes_de(usuario),
        join: sala in assoc(s, :sala),
        group_by: sala.id,
        order_by: [desc: sum(s.foco_segundos), asc: sala.nome],
        select: {sala, sum(s.foco_segundos), count(s.id)}
    )
  end
end
