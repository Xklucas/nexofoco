defmodule NexoFoco.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      NexoFocoWeb.Telemetry,
      NexoFoco.Repo,
      {DNSCluster, query: Application.get_env(:nexofoco, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: NexoFoco.PubSub},
      # Salas ao vivo (NexoFoco.SalaAoVivo): o Registry acha o processo de cada sala
      # pelo código, e o DynamicSupervisor inicia um processo por sala aberta.
      # O Registry vem antes, porque as salas se registram nele ao iniciar.
      {Registry, keys: :unique, name: NexoFoco.SalaAoVivo.Registry},
      {DynamicSupervisor, name: NexoFoco.SalaAoVivo.Supervisor, strategy: :one_for_one},
      # Quem está em cada sala (NexoFocoWeb.Presence). Usa o PubSub, que vem antes.
      NexoFocoWeb.Presence,
      # Start to serve requests, typically the last entry
      NexoFocoWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: NexoFoco.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    NexoFocoWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
