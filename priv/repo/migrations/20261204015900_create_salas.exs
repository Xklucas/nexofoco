defmodule NexoFoco.Repo.Migrations.CreateSalas do
  use Ecto.Migration

  def change do
    create table(:salas) do
      add :nome, :string, null: false
      add :tema, :string, null: false
      add :foco_min, :integer, null: false
      add :intervalo_min, :integer, null: false
      add :ciclos, :integer, null: false
      add :codigo, :string, size: 6, null: false
      add :anfitriao_id, references(:usuarios, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:salas, [:codigo])
    create index(:salas, [:anfitriao_id])
  end
end
