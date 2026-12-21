defmodule AshSDUI.ShellTest do
  # FR-DS-12, FR-DS-14, FR-DS-16..FR-DS-19, FR-DS-24, FR-DS-27: one shell
  # LiveView behind one route; layers load, reuse, and patch.
  use ExUnit.Case, async: false

  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopLine
  alias AshSDUI.TestFixtures.ShopOrder
  alias AshSDUI.TestFixtures.ShopProduct
  alias AshSDUI.TestFixtures.ShopRouter

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(ShopDomain))

    order = Ash.create!(ShopOrder, %{number: "A-1"}, domain: ShopDomain)
    product = Ash.create!(ShopProduct, %{name: "Bolt"}, domain: ShopDomain)

    line =
      Ash.create!(ShopLine, %{quantity: 2, order_id: order.id, product_id: product.id},
        domain: ShopDomain
      )

    other_order = Ash.create!(ShopOrder, %{number: "B-2"}, domain: ShopDomain)

    Ash.create!(ShopLine, %{quantity: 9, order_id: other_order.id}, domain: ShopDomain)

    %{order: order, product: product, order_line: line}
  end

  defp intent(socket, name),
    do: Enum.find(socket.assigns.ash_sdui_view.intents, &(&1.name == name))

  test "the router macro emits one catch-all live route and its post twin" do
    live_routes =
      ShopRouter.__routes__()
      |> Enum.filter(&match?(%{metadata: %{phoenix_live_view: _}}, &1))

    assert [
             %{verb: :get, path: "/shop/*ash_sdui_path"},
             %{verb: :post, path: "/shop/*ash_sdui_path"}
           ] = live_routes
  end

  test "generated forms recover only in the same layer and context", %{order: order} do
    path = "/shop/shop_orders/new"
    {live_view, socket} = ScreenTest.visit(ShopRouter, path)
    id = recovery_id(live_view, socket)
    {reloaded, again} = ScreenTest.visit(ShopRouter, path)
    assert recovery_id(reloaded, again) == id

    {edit, editing} = ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}/edit")
    refute recovery_id(edit, editing) == id

    tenant = put_in(socket.assigns.ash_sdui_context.tenant, "another-company")
    actor = put_in(socket.assigns.ash_sdui_context.actor, %{id: "another-person"})
    refute recovery_id(live_view, tenant) == id
    refute recovery_id(live_view, actor) == id
  end

  defp recovery_id(live_view, socket) do
    html = ScreenTest.render(live_view, socket)
    assert [_, id] = Regex.run(~r/<form[^>]*id="(ash-sdui-form-[^"]+)"/, html)
    id
  end

  test "an index layer mounts with patch intents", %{order: order} do
    {_live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/shop_orders")

    assert socket.assigns.ash_sdui_resource == ShopOrder
    assert socket.assigns.ash_sdui_view.mode == :index
    assert Enum.any?(socket.assigns.records, &(&1.id == order.id))
    assert intent(socket, :create).target == {:patch, "/shop/shop_orders/new"}
    assert intent(socket, :show).target == {:patch, "/shop/shop_orders/:id"}
  end

  test "a child layer is scoped by its relationship", %{order: order, order_line: line} do
    {_live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}/lines")

    assert [%{resource: ShopOrder}] = socket.assigns.ash_sdui_layers
    assert Enum.map(socket.assigns.records, & &1.id) == [line.id]
    assert intent(socket, :show).target == {:patch, "/shop/shop_orders/#{order.id}/lines/:id"}
  end

  test "a child record of another parent is not found", %{order_line: line} do
    other = Ash.create!(ShopOrder, %{number: "C-3"}, domain: ShopDomain)

    {_live_view, socket} =
      ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{other.id}/lines/#{line.id}")

    assert socket.assigns.ash_sdui_error == :not_found
  end

  test "a to-one layer shows the related record", %{
    order: order,
    order_line: line,
    product: product
  } do
    {_live_view, socket} =
      ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}/lines/#{line.id}/product")

    assert socket.assigns.subject.id == product.id
    assert length(socket.assigns.ash_sdui_layers) == 2
  end

  test "pushing a layer reuses the unchanged ones and back loads nothing", %{
    order: order,
    order_line: line
  } do
    {_live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}")
    [order_layer_snapshot] = [socket.assigns.ash_sdui_top]

    socket = ScreenTest.patch(socket, ShopRouter, "/shop/shop_orders/#{order.id}/lines")
    assert socket.assigns.ash_sdui_last_navigation == %{loaded: 1, reused: 1, depth: 2}
    assert [%{path: path}] = socket.assigns.ash_sdui_layers
    assert path == order_layer_snapshot.path

    socket =
      ScreenTest.patch(socket, ShopRouter, "/shop/shop_orders/#{order.id}/lines/#{line.id}")

    assert socket.assigns.ash_sdui_last_navigation == %{loaded: 1, reused: 1, depth: 2}

    socket = ScreenTest.patch(socket, ShopRouter, "/shop/shop_orders/#{order.id}")
    assert socket.assigns.ash_sdui_last_navigation == %{loaded: 0, reused: 1, depth: 1}
    assert socket.assigns.subject.id == order.id
  end

  test "show layers derive based-on intents", %{order: order} do
    {_live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}")

    # Order has_many payments: the based-on create opens the child layer.
    assert intent(socket, :new_shop_payment).target ==
             {:patch, "/shop/shop_orders/:id/payments/new"}

    # No relationship back from Order: the based-on create opens the root form.
    assert intent(socket, :new_shop_shipment).target ==
             {:patch, "/shop/shop_shipments/new?order_id=:id"}
  end

  test "state machine transitions are visible by state", %{order: order} do
    {_live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}")

    assert intent(socket, :pay).visible_when == {:record, :state, [:pending]}
    assert intent(socket, :ship).visible_when == {:record, :state, [:paid]}
  end

  test "the menu and breadcrumbs are derived", %{order: order} do
    {_live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}/lines")

    assert [%{title: "Shop domain", items: items}] = socket.assigns.ash_sdui_menu
    assert Enum.any?(items, &(&1.path == "/shop/shop_orders"))
    refute Enum.any?(items, &(&1.resource == AshSDUI.TestFixtures.ShopVault))

    assert [%{path: "/shop/shop_orders/" <> _}, %{path: "/shop/shop_orders/" <> _}] =
             socket.assigns.ash_sdui_breadcrumbs
  end

  test "presentation is data: router default and per-resource override", %{order: order} do
    {_live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}")
    assert socket.assigns.ash_sdui_presentation == :miller

    {_live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/shop_customers")
    assert socket.assigns.ash_sdui_presentation == :drawer
  end

  test "a registered component is a layer" do
    {live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/_dashboard")

    assert %{kind: :component} = socket.assigns.ash_sdui_top
    html = ScreenTest.render(live_view, socket)
    assert html =~ "Dashboard"
  end

  test "unknown paths raise a 404 error" do
    assert_raise AshSDUI.Shell.NotFoundError, fn ->
      ScreenTest.visit(ShopRouter, "/shop/nope")
    end
  end

  test "the shell renders the stack, menu, and breadcrumbs", %{order: order, order_line: line} do
    {live_view, socket} =
      ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}/lines/#{line.id}")

    html = ScreenTest.render(live_view, socket)
    assert html =~ ~s(data-presentation="miller")
    assert html =~ ~s(href="/shop/shop_orders")
    assert html =~ "A-1"
  end
end
