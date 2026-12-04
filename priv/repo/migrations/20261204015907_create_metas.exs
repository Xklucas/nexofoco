defmodule NexoFoco.Repo.Migrations.CreateMetas do
  use Ecto.Migration

  def change do
    # As metas que cada pessoa definiu para uma sessão
    create table(:metas) do
      add :sessao_id, references(:sessoes, on_delete: :delete_all), null: false
      add :usuario_id, references(:usuarios, on_delete: :delete_all), null: false
      add :titulo, :string, null: false
      add :concluida, :boolean, null: false, default: false

      timestamps(type: :utc_datetime)
    end

    create index(:metas, [:sessao_id])
    create index(:metas, [:usuario_id])
  end
end
