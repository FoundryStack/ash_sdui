defmodule AshSDUI.Registry do
  @moduledoc """
  Component registry: maps an SDUI component name (`"AshSDUI.RecordList@v1"`)
  to the module that renders it.

  A name can be claimed by more than one module, for example the core
  semantic renderer and a renderer kit such as `ash_sdui_daisyui`. The entry
  with the higher `precedence` (module function `__ash_sdui_precedence__/0`,
  default `0`) owns the name, whatever the load order; on a tie the latest
  registration wins. Removing the kit dependency removes its entries, so core
  rendering comes back without a flag.
  """

  @table :ash_sdui_registry_ets
  @key {__MODULE__, :components}

  def init_table do
    ensure_ets_table()
    discover_components()
  end

  defp ensure_ets_table do
    unless :ets.whereis(@table) do
      try do
        :ets.new(@table, [:set, :public, :named_table])
      rescue
        _ -> :ok
      catch
        _, _ -> :ok
      end
    end

    # Try to migrate entries from persistent_term to ETS
    # (but don't fail if anything goes wrong)
    try do
      case :persistent_term.get(@key, nil) do
        nil ->
          :ok

        map ->
          Enum.each(map, fn {name, entry} ->
            try do
              :ets.insert(@table, {name, entry})
            rescue
              _ -> :ok
            catch
              _, _ -> :ok
            end
          end)
      end
    rescue
      _ -> :ok
    catch
      _, _ -> :ok
    end

    :ets.whereis(@table)
  end

  def register(name, module, meta) do
    entry =
      meta
      |> Map.put_new(:precedence, 0)
      |> Map.merge(%{module: module, name: name})

    # Register in persistent_term (always available, even at compile-time)
    :global.set_lock({@key, self()})

    winner =
      try do
        current = all_map()
        winner = winning_entry(Map.get(current, name), entry)
        :persistent_term.put(@key, Map.put(current, name, winner))
        winner
      after
        :global.del_lock({@key, self()})
      end

    # Try to also add to ETS if table exists
    _ = safe_ets_insert(@table, {name, winner})

    :ok
  end

  @doc """
  Returns the module registered under `name`, or `default` when no module
  claims it.

  Callers that render a semantic node directly (instead of through
  `AshSDUI.Components.SDUIRoot`) use this so a renderer kit can own the node.
  """
  def module_for(name, default) do
    case lookup(name) do
      {:ok, %{module: module}} -> module
      _ -> default
    end
  end

  defp winning_entry(
         %{module: module, precedence: precedence} = existing,
         %{module: new_module, precedence: new_precedence}
       )
       when module != new_module and precedence > new_precedence,
       do: existing

  defp winning_entry(_existing, entry), do: entry

  defp safe_ets_insert(table, entry) do
    try do
      :ets.insert(table, entry)
    rescue
      _ -> :error
    catch
      _, _ -> :error
    end
  end

  def lookup(name) do
    ensure_ets_table()

    if registry_empty?() do
      discover_components()
    end

    case try_ets_lookup(name) do
      {:ok, entry} ->
        {:ok, entry}

      _ ->
        discover_components()

        case try_ets_lookup(name) do
          {:ok, entry} -> {:ok, entry}
          _ -> lookup_in_map(name)
        end
    end
  end

  def all do
    ensure_ets_table()

    if registry_empty?() do
      discover_components()
    end

    case try_ets_all() do
      {:ok, entries} -> entries
      _ -> Map.values(all_map())
    end
  end

  def discover_components do
    Application.loaded_applications()
    |> Enum.each(fn {app, _, _} ->
      app
      |> Application.spec(:modules)
      |> List.wrap()
      |> Enum.each(&discover_component_module/1)
    end)

    :ok
  end

  defp try_ets_all do
    try do
      entries =
        @table
        |> :ets.match({:_, :"$1"})
        |> List.flatten()

      {:ok, entries}
    rescue
      _ -> :error
    catch
      _, _ -> :error
    end
  end

  defp try_ets_lookup(name) do
    try do
      case :ets.lookup(@table, name) do
        [{^name, entry}] -> {:ok, entry}
        [] -> :error
      end
    rescue
      _ -> :error
    catch
      _, _ -> :error
    end
  end

  defp lookup_in_map(name) do
    map = all_map()

    case Map.get(map, name) do
      nil -> {:error, :not_found}
      entry -> {:ok, entry}
    end
  end

  defp all_map do
    case :persistent_term.get(@key, nil) do
      nil -> %{}
      map -> map
    end
  end

  defp registry_empty? do
    case try_ets_all() do
      {:ok, []} -> map_size(all_map()) == 0
      {:ok, _entries} -> false
      _ -> map_size(all_map()) == 0
    end
  end

  defp precedence(module) do
    if function_exported?(module, :__ash_sdui_precedence__, 0),
      do: module.__ash_sdui_precedence__(),
      else: 0
  end

  defp discover_component_module(module) do
    with {:module, module} <- Code.ensure_loaded(module),
         true <- function_exported?(module, :__ash_sdui_component_name__, 0),
         true <- function_exported?(module, :__ash_sdui_fragment__, 0),
         true <- function_exported?(module, :__ash_sdui_subject_types__, 0) do
      register(
        module.__ash_sdui_component_name__(),
        module,
        %{
          fragment: module.__ash_sdui_fragment__(),
          subject_types: module.__ash_sdui_subject_types__(),
          precedence: precedence(module)
        }
      )
    else
      _ -> :ok
    end
  end
end
