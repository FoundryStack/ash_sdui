defmodule AshSDUI.DetailSectionsTest do
  # FR-DS-38: `config :ash_sdui, :detail_sections` adds a card block to every resource with an
  # extension (or for which a function says yes), after the record detail, in list order;
  # other cards draw none.
  use ExUnit.Case, async: false

  alias AshSDUI.DetailSections
  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.ShopCustomer
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopOrder
  alias AshSDUI.TestFixtures.ShopProduct

  defmodule History do
    @moduledoc false
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <section data-block="history">History of {inspect(@resource)} {@subject.id}</section>
      """
    end
  end

  defmodule Files do
    @moduledoc false
    use Phoenix.Component

    def render(assigns), do: ~H(<section data-block="files">Files</section>)
  end

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/blocks" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain)
    end
  end

  def files?(resource), do: resource in [ShopOrder, ShopCustomer]

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(ShopDomain))

    Application.put_env(:ash_sdui, :detail_sections, [
      {AshSDUI.TestFixtures.StateMachine, History},
      {&__MODULE__.files?/1, Files}
    ])

    on_exit(fn -> Application.delete_env(:ash_sdui, :detail_sections) end)
  end

  test "blocks match by extension or function, in configured order" do
    assert DetailSections.for_resource(ShopOrder) == [History, Files]
    assert DetailSections.for_resource(ShopCustomer) == [Files]
    assert DetailSections.for_resource(ShopProduct) == []
  end

  test "a card draws its blocks after the record detail with the record" do
    order = Ash.create!(ShopOrder, %{number: "A-1"}, domain: ShopDomain)

    {live_view, socket} = ScreenTest.visit(Router, "/blocks/shop_orders/#{order.id}")
    html = ScreenTest.render(live_view, socket)

    assert html =~ ~r/A-1.*data-block="history".*data-block="files"/s
    assert html =~ "History of AshSDUI.TestFixtures.ShopOrder #{order.id}"
  end

  test "a card of a resource no entry matches draws no block" do
    customer = Ash.create!(ShopCustomer, %{name: "Ann"}, domain: ShopDomain)

    Application.put_env(:ash_sdui, :detail_sections, [
      {AshSDUI.TestFixtures.StateMachine, History}
    ])

    {live_view, socket} = ScreenTest.visit(Router, "/blocks/shop_customers/#{customer.id}")
    refute ScreenTest.render(live_view, socket) =~ "data-block"
  end
end
