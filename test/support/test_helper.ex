defmodule AshSDUI.TestHelper do
  @moduledoc false

  defmacro __using__(_opts) do
    quote do
      use ExUnit.Case, async: true
    end
  end

  @doc """
  Stops the ETS tables of `resources` and waits until each shared table's
  manager is gone, so the next test never writes into a dying table.
  `Ash.DataLayer.Ets.stop/1` alone only sends the manager a shutdown.
  """
  def reset_ets(resources) do
    resources
    |> List.wrap()
    |> Enum.each(fn resource ->
      manager = Process.whereis(Module.concat(resource, TableManager))
      ref = manager && Process.monitor(manager)
      Ash.DataLayer.Ets.stop(resource)

      if ref do
        receive do
          {:DOWN, ^ref, :process, _pid, _reason} -> :ok
        end
      end
    end)
  end
end
