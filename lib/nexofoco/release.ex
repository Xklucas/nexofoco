defmodule NexoFoco.Release do
  @moduledoc """
  Tarefas de banco para a versão de produção (a release), que roda sem o Mix.

  O script `rel/overlays/bin/start` chama estas funções a cada vez que o servidor
  sobe: no plano grátis do Render não há comando antes do deploy nem terminal, então
  as migrations e os dados de exemplo entram na subida.
  """
  @app :nexofoco

  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  @doc """
  Roda o `priv/repo/seeds.exs`: as três contas de exemplo, as salas e o histórico.
  O script não cria de novo o que já existe, então pode rodar a cada subida.
  """
  def seed do
    load_app()
    seeds = Application.app_dir(@app, "priv/repo/seeds.exs")

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, fn _repo -> Code.eval_file(seeds) end)
    end
  end

  def rollback(repo, version) do
    load_app()
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :down, to: version))
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    # Many platforms require SSL when connecting to the database
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end
end
