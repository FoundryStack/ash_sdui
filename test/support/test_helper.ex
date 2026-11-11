defmodule AshSDUI.TestHelper do
  @moduledoc false

  defmacro __using__(_opts) do
    quote do
      use ExUnit.Case, async: true
    end
  end

  @doc "Stops a resource's ETS table and waits until its owner has exited."
  def stop_ets(resource) do
    if pid = Process.whereis(Module.concat(resource, Ash.DataLayer.Ets.TableManager)) do
      ref = Process.monitor(pid)
      Ash.DataLayer.Ets.stop(resource)

      receive do
        {:DOWN, ^ref, :process, ^pid, _reason} -> :ok
      end
    end

    :ok
  end
end
