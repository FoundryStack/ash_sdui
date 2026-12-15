defmodule AshSDUI.CardSectionsTest do
  # FR-DS-39: `ui_section` groups card and form fields under headings; `ui_tab` splits the
  # card into tabs (active one in `?tab=`), and a `related:` tab lists the relationship's
  # rows with the screen intents it names, which leave the card toolbar.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias AshSDUI.ScreenTest
  alias AshSDUI.ScreenTest.Buttons
  alias AshSDUI.TestFixtures.ShopCustomer
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopOrder

  defmodule CustomerUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.ShopCustomer)
      ui_field(:name)
      ui_section(:main, label: "Main", fields: [:name])
      ui_tab(:details, label: "Details", sections: [:main])
      ui_tab(:orders, label: "Orders", related: :orders, intents: [:new_shop_order])
    end
  end

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/sec" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain,
        ui: %{AshSDUI.TestFixtures.ShopCustomer => AshSDUI.CardSectionsTest.CustomerUI}
      )
    end
  end

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(ShopDomain))
    customer = Ash.create!(ShopCustomer, %{name: "Ann"}, domain: ShopDomain)
    Ash.create!(ShopOrder, %{number: "A-77", customer_id: customer.id}, domain: ShopDomain)
    %{path: "/sec/shop_customers/#{customer.id}"}
  end

  defp visit(path) do
    {live_view, socket} = ScreenTest.visit(Router, path)
    {live_view, socket, ScreenTest.render(live_view, socket)}
  end

  test "the first tab is active: its section shows, related rows are not read", %{path: path} do
    {live_view, socket, html} = visit(path)

    assert html =~ ~r/data-tab="details".*Main.*Ann/s
    assert %{attrs: %{"aria-selected" => "true"}} = Buttons.find(html, "tab.details")
    refute html =~ "A-77"
    refute html =~ "new_shop_order"
    assert %Ash.NotLoaded{} = socket.assigns.subject.orders

    {:ok, socket} = Buttons.press(live_view, socket, "tab.orders")
    assert {:live, :patch, %{to: to}} = socket.redirected
    assert to == path <> "?tab=orders"
  end

  test "a related tab lists the rows and draws the intents it names", %{path: path} do
    {_live_view, _socket, html} = visit(path <> "?tab=orders")

    assert html =~ ~r/data-tab="orders".*A-77/s
    assert html =~ ~r/data-tab="orders".*new_shop_order/s
    refute html =~ ~r/data-section="main"/
  end

  test "the form groups its fields under the section heading", %{path: path} do
    {_live_view, _socket, html} = visit(path <> "/edit")

    assert html =~ ~r/data-section="main"[^>]*>\s*Main.*name="shop_customer\[name\]"/s
  end

  test "sections name real fields, tabs name declared sections and relationships" do
    stderr =
      capture_io(:stderr, fn ->
        Code.compile_string("""
        defmodule AshSDUI.CardSectionsTest.Bad#{System.unique_integer([:positive])} do
          use AshSDUI.Resource.Standalone

          sdui do
            for_resource(AshSDUI.TestFixtures.ShopCustomer)
            ui_section(:main, fields: [:nmae])
            ui_tab(:one, sections: [:extra])
            ui_tab(:two, related: :invoices)
          end
        end
        """)
      end)

    assert stderr =~ "ui_section :main names unknown field :nmae"
    assert stderr =~ "ui_tab :one names section :extra, which is not declared"
    assert stderr =~ "ui_tab :two lists :invoices, which is not a relationship"
  end
end
