defmodule AshSDUI.ShellPathTest do
  # FR-DS-15, FR-DS-18, FR-DS-19: the URL is a stack of layers (pure parsing).
  use ExUnit.Case, async: true

  alias AshSDUI.Shell.Layer
  alias AshSDUI.Shell.Path
  alias AshSDUI.TestFixtures.CheckoutFlow
  alias AshSDUI.TestFixtures.ShopCustomer
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopInvoice
  alias AshSDUI.TestFixtures.ShopLine
  alias AshSDUI.TestFixtures.ShopOrder
  alias AshSDUI.TestFixtures.ShopProduct

  @config %{
    sources: [ShopDomain],
    except: [AshSDUI.TestFixtures.ShopVault],
    ui: %{},
    base: "/shop",
    opts: [],
    components: [{:dashboard, {AshSDUI.TestFixtures.ShopDashboard, :render}}],
    flows: [CheckoutFlow],
    presentation: :stack,
    presentations: %{}
  }

  defp parse(path), do: Path.parse(@config, String.split(path, "/", trim: true))

  defp shape({:ok, layers}), do: Enum.map(layers, &{&1.resource, &1.mode, &1.path})

  test "a root path is an empty stack" do
    assert {:ok, []} = parse("/")
  end

  test "collection, new, record, and edit segments" do
    assert shape(parse("/shop_orders")) == [{ShopOrder, :index, "/shop/shop_orders"}]
    assert shape(parse("/shop_orders/new")) == [{ShopOrder, :new, "/shop/shop_orders/new"}]
    assert shape(parse("/shop_orders/O1")) == [{ShopOrder, :show, "/shop/shop_orders/O1"}]

    assert shape(parse("/shop_orders/O1/edit")) == [
             {ShopOrder, :show, "/shop/shop_orders/O1"},
             {ShopOrder, :edit, "/shop/shop_orders/O1/edit"}
           ]
  end

  test "a to-many relationship pushes a scoped child layer" do
    assert {:ok, [order, lines]} = parse("/shop_orders/O1/lines")
    assert %Layer{resource: ShopOrder, mode: :show, id: "O1"} = order

    assert %Layer{
             resource: ShopLine,
             mode: :index,
             scope: {:order_id, :id},
             collection_path: "/shop/shop_orders/O1/lines",
             record_path: "/shop/shop_orders/O1/lines/:id"
           } = lines

    assert shape(parse("/shop_orders/O1/lines/L1")) == [
             {ShopOrder, :show, "/shop/shop_orders/O1"},
             {ShopLine, :show, "/shop/shop_orders/O1/lines/L1"}
           ]
  end

  test "new under a relationship presets the parent key" do
    assert {:ok, [_order, %Layer{mode: :new, resource: ShopLine, scope: {:order_id, :id}}]} =
             parse("/shop_orders/O1/lines/new")
  end

  test "a to-one relationship shows the related record" do
    assert {:ok, [_order, invoice]} = parse("/shop_orders/O1/invoice")
    assert %Layer{resource: ShopInvoice, mode: :show, id: nil, via: :invoice} = invoice
    assert invoice.record_path == "/shop/shop_orders/O1/invoice"

    assert {:ok, [_order, _line, %Layer{resource: ShopProduct, via: :product}]} =
             parse("/shop_orders/O1/lines/L1/product")
  end

  test "a picker field of a form pushes a pick layer, and a candidate can be drilled into" do
    assert {:ok, [_order, _line, _edit, pick]} = parse("/shop_orders/O1/lines/L1/edit/product")
    assert %Layer{resource: ShopProduct, mode: :pick, pick: :product_id} = pick
    assert pick.path == "/shop/shop_orders/O1/lines/L1/edit/product"

    assert shape(parse("/shop_orders/O1/lines/L1/edit/product/P7")) |> List.last() ==
             {ShopProduct, :show, "/shop/shop_orders/O1/lines/L1/edit/product/P7"}
  end

  test "deep nesting is just path length" do
    assert {:ok, layers} = parse("/shop_customers/C1/orders/O1/lines/L1/product")
    assert Enum.map(layers, & &1.resource) == [ShopCustomer, ShopOrder, ShopLine, ShopProduct]
  end

  test "unknown, excluded, and reserved segments are not found" do
    assert {:error, :not_found} = parse("/nope")
    assert {:error, :not_found} = parse("/shop_vaults")
    assert {:error, :not_found} = parse("/shop_orders/O1/nope")
    assert {:error, :not_found} = parse("/shop_payments/P1/edit")
    assert {:error, :not_found} = parse("/shop_orders/O1/edit/nope")
  end

  test "component and flow layers" do
    assert {:ok, [%Layer{kind: :component, component: {_, :render}, path: "/shop/_dashboard"}]} =
             parse("/_dashboard")

    assert {:ok,
            [%Layer{kind: :flow, step: :payment, resource: AshSDUI.TestFixtures.ShopPayment}]} =
             parse("/_flow/checkout/payment")

    assert {:error, :not_found} = parse("/_flow/checkout/nope")
  end

  test "back pops one layer" do
    {:ok, layers} = parse("/shop_orders/O1/lines/L1")
    assert Path.back_path(layers) == "/shop/shop_orders/O1"

    {:ok, [order]} = parse("/shop_orders/O1")
    assert Path.back_path([order]) == "/shop/shop_orders"
  end

  test "children and pickers of a layer are derived from relationships" do
    {:ok, [order]} = parse("/shop_orders/O1")
    children = Path.children(@config, order)
    assert {"Lines", "/shop/shop_orders/O1/lines"} in children
    assert {"Invoice", "/shop/shop_orders/O1/invoice"} in children
    assert {"Customer", "/shop/shop_orders/O1/customer"} in children

    {:ok, [_order, _line, edit]} = parse("/shop_orders/O1/lines/L1/edit")

    assert [{"Product", "/shop/shop_orders/O1/lines/L1/edit/product"}] =
             Path.pickers(@config, edit)
  end
end
