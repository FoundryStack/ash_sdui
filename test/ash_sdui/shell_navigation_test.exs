defmodule AshSDUI.ShellNavigationTest do
  # FR-DS-20..FR-DS-23, FR-DS-25, FR-DS-26: navigation, path helpers, docs,
  # and flows come from the same declarations.
  use ExUnit.Case, async: false

  alias AshSDUI.Declaration
  alias AshSDUI.Flow
  alias AshSDUI.Paths
  alias AshSDUI.Shell.Docs
  alias AshSDUI.Shell.Navigation
  alias AshSDUI.TestFixtures.CheckoutFlow
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopOrder
  alias AshSDUI.TestFixtures.ShopPaths
  alias AshSDUI.TestFixtures.ShopPayment
  alias AshSDUI.TestFixtures.ShopRouter

  defp config, do: hd(Paths.configs(ShopRouter))

  test "path helpers are generated for every served resource" do
    order = %ShopOrder{id: "O1"}

    assert ShopPaths.shop_orders_path() == "/shop/shop_orders"
    assert ShopPaths.shop_order_path(order) == "/shop/shop_orders/O1"
    assert ShopPaths.shop_order_path("O1") == "/shop/shop_orders/O1"
    assert ShopPaths.new_shop_order_path() == "/shop/shop_orders/new"
    assert ShopPaths.edit_shop_order_path(order) == "/shop/shop_orders/O1/edit"
    assert ShopPaths.shop_order_lines_path(order) == "/shop/shop_orders/O1/lines"

    assert ShopPaths.shop_orders_path(filters: %{state: :pending}) ==
             "/shop/shop_orders?filters[state]=pending"

    refute function_exported?(ShopPaths, :shop_payment_edit_path, 1)
    refute function_exported?(ShopPaths, :edit_shop_payment_path, 1)
  end

  test "the menu groups resources by domain and hides unreadable ones" do
    assert [%{title: "Shop domain", items: items}] = Navigation.menu(config(), %{actor: nil})
    labels = Enum.map(items, & &1.label)
    assert "Shop orders" in labels
    refute "Shop vaults" in labels

    [%{items: items}] = Navigation.menu(config(), %{actor: %{id: 1}})
    assert "Shop vaults" in Enum.map(items, & &1.label)
  end

  test "the docs table is rendered from the config" do
    markdown = Docs.markdown(config())

    assert markdown =~ "## Shop domain"
    assert markdown =~ "| Shop orders | `/shop/shop_orders` |"
    assert markdown =~ "lines, payments, invoice"
  end

  test "the state machine recipe is built in and needs no config" do
    declaration = Declaration.build(ShopOrder, recipes: [])

    assert %{badge?: true, form?: false} = Declaration.get(declaration, :fields, :state)

    assert %{visible_when: {:record, :state, [:pending]}} =
             Declaration.get(declaration, :intents, :pay)

    assert %{source: {:recipe, AshSDUI.Recipe.StateMachine}} =
             Declaration.get(declaration, :intents, :ship)
  end

  test "based-on intents are derived from belongs_to keys of other creates" do
    declaration = Declaration.build(ShopOrder, recipes: [])

    assert %{target: {:screen, {:based_on, ShopPayment, :order_id}}, label: "New shop payment"} =
             Declaration.get(declaration, :intents, :new_shop_payment)
  end

  test "a declared flow is data" do
    flow = Flow.fetch!(CheckoutFlow)

    assert flow.name == :checkout
    assert Enum.map(flow.steps, & &1.name) == [:order, :payment]

    assert {:ok, %{resource: ShopPayment, carry: [order_id: {:step, :order, :id}]}} =
             Flow.step(flow, "payment")

    assert Flow.defaults(flow, :payment, %{"f" => %{"order" => "O1"}}) == %{"order_id" => "O1"}

    assert Flow.next_path(flow, "/shop", :order, %{id: "O1"}, %{}) ==
             "/shop/_flow/checkout/payment?f[order]=O1"

    assert Flow.next_path(flow, "/shop", :payment, %{id: "P1"}, %{"f" => %{"order" => "O1"}}) ==
             nil
  end
end

defmodule AshSDUI.ShopScreensTest do
  # FR-DS-23: one generated mount test per served resource screen.
  use ExUnit.Case, async: false

  setup do
    for resource <- Ash.Domain.Info.resources(AshSDUI.TestFixtures.ShopDomain),
        do: Ash.DataLayer.Ets.stop(resource)

    :ok
  end

  use AshSDUI.ScreenTest,
    router: AshSDUI.TestFixtures.ShopRouter,
    session: %{"actor" => %{id: 1}}
end
