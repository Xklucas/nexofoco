defmodule NexoFoco.Repo.Migrations.CreateParticipacoes do
  use Ecto.Migration

  def change do
    # Quem estudou em cada sessão (tabela de ligação entre sessoes e usuarios)
    create table(:participacoes) do
      add :sessao_id, references(:sessoes, on_delete: :delete_all), null: false
      add :usuario_id, references(:usuarios, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:participacoes, [:sessao_id, :usuario_id])
    create index(:participacoes, [:usuario_id])
  end
end
