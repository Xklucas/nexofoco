defmodule NexoFoco.Repo do
  use Ecto.Repo,
    otp_app: :nexofoco,
    adapter: Ecto.Adapters.Postgres
end
