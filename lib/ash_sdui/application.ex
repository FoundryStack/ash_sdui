defmodule AshSDUI.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      AshSDUI.Cache
    ]

    opts = [strategy: :one_for_one, name: AshSDUI.Supervisor]
    result = Supervisor.start_link(children, opts)

    # Build the component registry up front. Discovery scans every loaded
    # application's module list, so doing it at boot keeps it off the render
    # path. Compile-time registration would not survive into a release.
    AshSDUI.Registry.init_table()

    result
  end
end
