defmodule AshSDUI.TestHelper do
  @moduledoc false

  defmacro __using__(_opts) do
    quote do
      use ExUnit.Case, async: true
    end
  end

  @doc """
  Stops the ETS tables of `resources` and waits until each shared table's
  manager is gone and its table name is free, so the next test never writes
  into a dying table. `Ash.DataLayer.Ets.stop/1` alone only sends the manager
  a shutdown, and a named table can outlive its owner's `:DOWN` briefly; a
  new manager then wraps the dying table and the next write fails with
  `:table_not_found`.
  """
  def reset_ets(resources) do
    resources
    |> List.wrap()
    |> Enum.each(fn resource ->
      table = Ash.DataLayer.Ets.Info.table(resource)
      manager = Process.whereis(Module.concat(table, TableManager))
      ref = manager && Process.monitor(manager)
      Ash.DataLayer.Ets.stop(resource)

      if ref do
        receive do
          {:DOWN, ^ref, :process, _pid, _reason} -> :ok
        end
      end

      await_table_gone(table, 500)
    end)
  end

  defp await_table_gone(table, tries) do
    cond do
      :ets.whereis(table) == :undefined -> :ok
      tries == 0 -> raise "ETS table #{inspect(table)} outlived its manager"
      true -> retry_table_gone(table, tries)
    end
  end

  defp retry_table_gone(table, tries) do
    Process.sleep(2)
    await_table_gone(table, tries - 1)
  end

  @doc "Stops a resource's ETS table; see `reset_ets/1`."
  def stop_ets(resource) do
    reset_ets(resource)
    :ok
  end
end
