defmodule AshSDUI.ScreenMetadataTest do
  # FR-DS-29: a screen's path, title, area and key come from the resource and its
  # domain, and `screens:` overrides them as data; keys and paths stay unique.
  use ExUnit.Case, async: false

  alias AshSDUI.Paths
  alias AshSDUI.Routes
  alias AshSDUI.ScreenTest
  alias AshSDUI.Shell.Docs
  alias AshSDUI.Shell.Navigation
  alias AshSDUI.TestFixtures.ShopCustomer
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopOrder
  alias AshSDUI.TestFixtures.ShopProduct
  alias AshSDUI.TestFixtures.ShopShipment

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/app" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain,
        screens: %{
          AshSDUI.TestFixtures.ShopOrder => [path: "/orders", title: "Orders", area: :sales],
          AshSDUI.TestFixtures.ShopCustomer => [title: "Clients", area: :sales, key: "clients"],
          AshSDUI.TestFixtures.ShopShipment => [path: "dispatch"]
        }
      )
    end
  end

  defmodule ClashRouter do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/clash" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain,
        screens: %{
          AshSDUI.TestFixtures.ShopOrder => [path: "things"],
          AshSDUI.TestFixtures.ShopCustomer => [path: "things"],
          AshSDUI.TestFixtures.ShopProduct => [key: "things"]
        }
      )
    end
  end

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(ShopDomain))
    :ok
  end

  defp config(router), do: hd(Paths.configs(router))

  test "derived metadata stays when screens: says nothing" do
    config = config(Router)

    assert Routes.collection_path(config, ShopCustomer) == "/app/shop_customers"
    assert Routes.key(config, ShopShipment) == "dispatch"
    assert Navigation.area(config, ShopShipment) == ShopDomain
  end

  test "the shell serves a resource at its screens: path, and the derived one is gone" do
    order = Ash.create!(ShopOrder, %{number: "A-1"}, domain: ShopDomain)

    {_live_view, socket} = ScreenTest.visit(Router, "/app/orders")
    assert socket.assigns.ash_sdui_resource == ShopOrder
    assert socket.assigns.page_title == "Orders"
    assert Enum.any?(socket.assigns.records, &(&1.id == order.id))

    create = Enum.find(socket.assigns.ash_sdui_view.intents, &(&1.name == :create))
    assert create.target == {:patch, "/app/orders/new"}

    assert_raise AshSDUI.Shell.NotFoundError, fn ->
      ScreenTest.visit(Router, "/app/shop_orders")
    end

    {_live_view, socket} = ScreenTest.visit(Router, "/app/orders/#{order.id}")
    based_on = Enum.find(socket.assigns.ash_sdui_view.intents, &(&1.name == :new_shop_shipment))
    assert based_on.target == {:patch, "/app/dispatch/new?order_id=:id"}
  end

  test "the menu takes titles and areas from screens:, domains keep their place first" do
    assert [%{title: "Shop domain", area: ShopDomain}, sales] =
             Navigation.sections(config(Router))

    assert %{title: "Sales", area: :sales, domain: nil} = sales

    assert [
             %{key: "orders", label: "Orders", path: "/app/orders"},
             %{key: "clients", label: "Clients", path: "/app/shop_customers"}
           ] =
             sales.items
             |> Enum.sort_by(& &1.label, :desc)
             |> Enum.map(&Map.take(&1, [:key, :label, :path]))

    assert Docs.markdown(config(Router)) =~ "| Orders | `/app/orders` |"
  end

  test "generated tests and path helpers follow the screens: path" do
    assert "/app/orders/new" in ScreenTest.screens(Router)
    refute "/app/shop_orders" in ScreenTest.screens(Router)

    assert {:shop_orders_path, :collection, "/app/orders", nil} in Paths.helpers(Router)
  end

  test "two resources on one key or path are refused" do
    assert [
             {:key, "things", [ShopCustomer, ShopOrder, ShopProduct]},
             {:path, "things", [ShopCustomer, ShopOrder]}
           ] =
             ClashRouter
             |> config()
             |> Routes.conflicts()
             |> Enum.map(fn {kind, value, resources} -> {kind, value, Enum.sort(resources)} end)
             |> Enum.sort()

    assert_raise ArgumentError, ~r/screen path "things" is claimed by/, fn ->
      Paths.helpers(ClashRouter)
    end

    assert Routes.conflicts(config(Router)) == []
  end

  test "a screens: path is one segment" do
    assert_raise ArgumentError, ~r/must be one URL segment/, fn ->
      Routes.__config__(ShopDomain, [screens: %{ShopOrder => [path: "a/b"]}], "/x")
    end
  end
end
