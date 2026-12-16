defmodule Combat.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      CombatWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:combat, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Combat.PubSub},
      # Start a worker by calling: Combat.Worker.start_link(arg)
      # {Combat.Worker, arg},
      {Registry, keys: :unique, name: Combat.MatchRegistry},
      {DynamicSupervisor, name: Combat.MatchSupervisor, strategy: :one_for_one},
      # Start to serve requests, typically the last entry
      CombatWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Combat.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    CombatWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
