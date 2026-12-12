defmodule AshSDUIDaisyUI.ShellTest do
  # The kit renders the derived shell: the top layer and the ancestor layers
  # resolve their semantic nodes through the registry, so kit markup appears
  # in both without any per-screen code.
  use ExUnit.Case, async: false

  alias AshSDUI.ScreenTest

  defmodule Domain do
    @moduledoc false
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource(AshSDUIDaisyUI.ShellTest.KitOrder)
      resource(AshSDUIDaisyUI.ShellTest.KitLine)
    end
  end

  defmodule KitOrder do
    @moduledoc false
    use Ash.Resource, domain: AshSDUIDaisyUI.ShellTest.Domain, data_layer: Ash.DataLayer.Ets

    attributes do
      uuid_primary_key(:id)
      attribute(:number, :string, public?: true)
    end

    relationships do
      has_many(:lines, AshSDUIDaisyUI.ShellTest.KitLine,
        destination_attribute: :order_id,
        public?: true
      )
    end

    actions do
      defaults([:read, :destroy, create: [:number], update: [:number]])
    end
  end

  defmodule KitLine do
    @moduledoc false
    use Ash.Resource, domain: AshSDUIDaisyUI.ShellTest.Domain, data_layer: Ash.DataLayer.Ets

    attributes do
      uuid_primary_key(:id)
      attribute(:quantity, :integer, public?: true)
    end

    relationships do
      belongs_to(:order, AshSDUIDaisyUI.ShellTest.KitOrder,
        public?: true,
        attribute_public?: true,
        attribute_writable?: true
      )
    end

    actions do
      defaults([:read, :destroy, create: [:quantity, :order_id], update: [:quantity]])
    end
  end

  defmodule Router do
    @moduledoc false
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/kit" do
      ash_sdui_routes(AshSDUIDaisyUI.ShellTest.Domain, presentation: :panes)
    end
  end

  setup do
    for resource <- [KitOrder, KitLine], do: reset_ets(resource)

    order = Ash.create!(KitOrder, %{number: "K-1"}, domain: Domain)
    Ash.create!(KitLine, %{quantity: 3, order_id: order.id}, domain: Domain)

    %{order: order}
  end

  # Waits for the table manager to stop and the table name to be free, so no
  # test writes into a dying table (same contract as core's reset_ets/1).
  defp reset_ets(resource) do
    table = Ash.DataLayer.Ets.Info.table(resource)
    manager = Process.whereis(Module.concat(table, TableManager))
    ref = manager && Process.monitor(manager)
    Ash.DataLayer.Ets.stop(resource)
    if ref, do: assert_receive({:DOWN, ^ref, :process, _pid, _reason}, 5_000)
    await_table_gone(table, 500)
  end

  defp await_table_gone(table, tries) do
    cond do
      :ets.whereis(table) == :undefined ->
        :ok

      tries == 0 ->
        flunk("ETS table #{inspect(table)} outlived its manager")

      true ->
        Process.sleep(2)
        await_table_gone(table, tries - 1)
    end
  end

  test "the top layer of the shell renders through the kit" do
    {live_view, socket} = ScreenTest.visit(Router, "/kit/kit_orders")
    assert is_nil(socket.assigns.ash_sdui_error)

    html = ScreenTest.render(live_view, socket)

    assert html =~ "ash-sdui-shell"
    assert html =~ ~s(data-testid="record-list")
    assert html =~ "K-1"
  end

  test "ancestor layers render through the kit too", %{order: order} do
    {live_view, socket} = ScreenTest.visit(Router, "/kit/kit_orders/#{order.id}/lines")
    assert is_nil(socket.assigns.ash_sdui_error)

    html = ScreenTest.render(live_view, socket)

    assert html =~ ~s(data-presentation="panes")
    assert html =~ "ash-sdui-ancestor"
    # The ancestor is the order's detail layer: the kit renders it as a card.
    assert html =~ ~r/class="[^"]*\bcard\b[^"]*" data-testid="record-detail"/
    assert html =~ ~s(data-testid="record-list")
  end
end
