defmodule NexoFoco.Sessoes do
  @moduledoc """
  Sessões de estudo que já terminaram: gravar o resultado e consultar o histórico.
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
      from s in Sessao,
        join: p in Participacao,
        on: p.sessao_id == s.id and p.usuario_id == ^usuario.id,
        order_by: [desc: s.iniciada_em, desc: s.id],
        preload: [:sala, :metas]
    )
  end

  @doc """
  Uma sessão pelo id, com a sala, os participantes e as metas (cada uma com o seu
  dono). Levanta `Ecto.NoResultsError` se não existir, e o Phoenix responde 404.
  """
  def buscar_sessao!(id) do
    Sessao
    |> Repo.get!(id)
    |> Repo.preload([:sala, :participantes, metas: :usuario])
  end
end
