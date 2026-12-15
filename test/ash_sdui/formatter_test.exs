defmodule AshSDUI.FormatterTest do
  # FR-DS-42: `config :ash_sdui, :formatter, Mod` formats card and list values;
  # `ui_field format: :money` hands the hint to `Mod.format/3`, and `:default` keeps the
  # built-in display.
  use ExUnit.Case, async: false

  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopOrder

  defmodule Format do
    def format(value, :money, %{field: %{name: :number}, record: %{id: _}}),
      do: ["money:", value]

    def format(_value, _hint, _context), do: :default
  end

  defmodule OrderUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.ShopOrder)
      ui_field(:number, format: :money)
      ui_field(:state)
    end
  end

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/fmt" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain,
        ui: %{AshSDUI.TestFixtures.ShopOrder => AshSDUI.FormatterTest.OrderUI}
      )
    end
  end

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(ShopDomain))
    Application.put_env(:ash_sdui, :formatter, Format)
    on_exit(fn -> Application.delete_env(:ash_sdui, :formatter) end)
    %{order: Ash.create!(ShopOrder, %{number: "A-1"}, domain: ShopDomain)}
  end

  defp html(path) do
    {live_view, socket} = ScreenTest.visit(Router, path)
    ScreenTest.render(live_view, socket)
  end

  test "card and list format through the application module", %{order: order} do
    for path <- ["/fmt/shop_orders/#{order.id}", "/fmt/shop_orders"] do
      html = html(path)
      assert html =~ "money:A-1", path
      assert html =~ "pending", path
    end
  end

  test "without a formatter the built-in display stays", %{order: order} do
    Application.delete_env(:ash_sdui, :formatter)
    html = html("/fmt/shop_orders/#{order.id}")

    assert html =~ "A-1"
    refute html =~ "money:"
  end
end
