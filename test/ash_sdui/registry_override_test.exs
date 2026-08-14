defmodule AshSDUI.RegistryOverrideTest do
  @moduledoc """
  Host overrides and auto-discovery shared one flat map, and `lookup/1`
  re-ran `discover_components/0` on *any* miss. A single lookup for an
  unregistered name therefore re-registered every built-in component,
  silently reverting a host's override of a built-in name.
  """
  use ExUnit.Case, async: false

  defmodule MyRecordList do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <div data-testid="host-record-list"></div>
      """
    end
  end

  setup do
    AshSDUI.Cache.start_link()

    # Overrides live in their own persistent_term tier and outlive the test
    # process, so restore whatever was there before.
    previous = :persistent_term.get({AshSDUI.Registry, :overrides}, %{})

    on_exit(fn ->
      :persistent_term.put({AshSDUI.Registry, :overrides}, previous)

      if :ets.whereis(:ash_sdui_registry_ets) != :undefined do
        :ets.delete_all_objects(:ash_sdui_registry_ets)
      end
    end)

    :ok
  end

  test "a host override of a built-in name survives later discovery" do
    AshSDUI.Registry.register("AshSDUI.RecordList@v1", MyRecordList, %{
      fragment: "",
      subject_types: []
    })

    assert {:ok, %{module: MyRecordList}} = AshSDUI.Registry.lookup("AshSDUI.RecordList@v1")

    # Looking up an unknown name forces a discovery pass.
    assert {:error, :not_found} = AshSDUI.Registry.lookup("Definitely.Not.Registered@v1")

    assert {:ok, %{module: MyRecordList}} = AshSDUI.Registry.lookup("AshSDUI.RecordList@v1"),
           "discovery clobbered the host override"
  end

  test "built-in components are still discoverable" do
    assert {:ok, %{module: AshSDUI.Components.RecordForm}} =
             AshSDUI.Registry.lookup("AshSDUI.RecordForm@v1")
  end
end
