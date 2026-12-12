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

  A name given to `register/3` is an explicit override and always beats a
  discovered module; precedence decides only within each tier.
  """

  # Component names resolve from two tiers:
  #
  #   * `@builtin_key` -- written by `discover_components/0`, which scans loaded
  #     applications for modules exporting `__ash_sdui_component_name__/0`.
  #   * `@override_key` -- written by `register/3`, i.e. explicit host wiring.
  #
  # Overrides always win. Keeping them apart matters because discovery re-runs,
  # and when both tiers shared one map a single discovery pass would overwrite a
  # host's override of a built-in name.
  #
  # `persistent_term` is the source of truth. ETS is a read cache that is only
  # populated from it, so it can never hold an entry the tiers disagree with.

  @table :ash_sdui_registry_ets
  @builtin_key {__MODULE__, :components}
  @override_key {__MODULE__, :overrides}
  @discovered_key {__MODULE__, :discovered?}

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

    :ets.whereis(@table)
  end

  @doc """
  Registers a component under `name`, taking precedence over any discovered
  component of the same name.
  """
  def register(name, module, meta) do
    entry =
      meta
      |> Map.put_new(:precedence, 0)
      |> Map.merge(%{module: module, name: name})

    winner = put_tier(@override_key, name, entry)
    _ = safe_ets_insert(@table, {name, winner})

    :ok
  end

  defp put_tier(key, name, entry) do
    :global.set_lock({key, self()})

    try do
      current = :persistent_term.get(key, %{})
      winner = winning_entry(Map.get(current, name), entry)
      :persistent_term.put(key, Map.put(current, name, winner))
      winner
    after
      :global.del_lock({key, self()})
    end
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
    ensure_discovered()

    case try_ets_lookup(name) do
      {:ok, entry} ->
        {:ok, entry}

      _ ->
        case Map.fetch(all_map(), name) do
          {:ok, entry} ->
            _ = safe_ets_insert(@table, {name, entry})
            {:ok, entry}

          :error ->
            {:error, :not_found}
        end
    end
  end

  def all do
    ensure_ets_table()
    ensure_discovered()

    Map.values(all_map())
  end

  # Discovery is a full scan of every loaded application's module list, so it
  # runs once rather than on every lookup miss. `init_table/0` (called from the
  # application supervisor) normally gets here first.
  #
  # The builtin tier is also checked for emptiness, not just the flag: callers
  # (notably tests) reset the tier directly, and a stale flag would otherwise
  # leave the registry permanently empty.
  defp ensure_discovered do
    if :persistent_term.get(@discovered_key, false) and
         :persistent_term.get(@builtin_key, %{}) != %{} do
      :ok
    else
      discover_components()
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

    :persistent_term.put(@discovered_key, true)

    # Overrides win, so refresh the read cache rather than leaving stale
    # built-ins that discovery just re-registered.
    prime_ets_cache()

    :ok
  end

  defp prime_ets_cache do
    Enum.each(all_map(), fn {name, entry} ->
      _ = safe_ets_insert(@table, {name, entry})
    end)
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

  defp all_map do
    Map.merge(
      :persistent_term.get(@builtin_key, %{}),
      :persistent_term.get(@override_key, %{})
    )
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
      name = module.__ash_sdui_component_name__()

      entry = %{
        module: module,
        name: name,
        fragment: module.__ash_sdui_fragment__(),
        subject_types: module.__ash_sdui_subject_types__(),
        precedence: precedence(module)
      }

      _ = put_tier(@builtin_key, name, entry)
    else
      _ -> :ok
    end
  end
end
