defmodule NexoFoco.Repo.Migrations.CreateUsuarios do
  use Ecto.Migration

  def change do
    create table(:usuarios) do
      add :nome, :string, null: false
      # Guardado sempre em minúsculas (o changeset de cadastro converte)
      add :email, :string, null: false
      # Só o hash: a senha em texto nunca chega ao banco
      add :senha_hash, :string, null: false
      add :cor, :string, null: false, default: "green"

      timestamps(type: :utc_datetime)
    end

    create unique_index(:usuarios, [:email])
  end
end
