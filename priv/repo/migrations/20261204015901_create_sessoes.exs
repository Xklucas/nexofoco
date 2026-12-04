defmodule NexoFoco.Repo.Migrations.CreateSessoes do
  use Ecto.Migration

  def change do
    # Uma sessão de estudo que já terminou: é o que aparece no histórico e no resumo
    create table(:sessoes) do
      add :sala_id, references(:salas, on_delete: :delete_all), null: false
      add :iniciada_em, :utc_datetime, null: false
      add :encerrada_em, :utc_datetime, null: false
      # "concluida" (fez todos os ciclos) ou "encerrada" (o anfitrião parou antes)
      add :motivo, :string, null: false
      add :ciclos_concluidos, :integer, null: false, default: 0
      # Cópia de salas.ciclos no momento da sessão: a sala pode mudar depois
      add :ciclos_planejados, :integer, null: false
      add :fases_puladas, :integer, null: false, default: 0
      add :foco_segundos, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create index(:sessoes, [:sala_id])
  end
end
