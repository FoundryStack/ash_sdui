defmodule AshSDUI.DeclaredIntentsTest do
  # FR-DS-34: `intents :declared` - a declared UI module shows only the intents it declares;
  # a name-only `ui_intent` keeps the derived or recipe intent with its shape.
  use ExUnit.Case, async: false

  alias AshSDUI.Declaration
  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopOrder

  defmodule OnlyDeclaredUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.ShopOrder)
      intents(:declared)

      ui_intent(:create)
      ui_intent(:pay)
      ui_intent(:export, label: "Export", target: {:event, "export"}, placement: :toolbar)
    end
  end

  defmodule MergedUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.ShopOrder)
      ui_intent(:export, label: "Export", target: {:event, "export"}, placement: :toolbar)
      ui_intent(:create, target: {:event, "quick_create"})
      ui_intent(:destroy, target: {:ash_action, :ship})
    end
  end

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/declared" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain,
        ui: %{AshSDUI.TestFixtures.ShopOrder => AshSDUI.DeclaredIntentsTest.OnlyDeclaredUI}
      )
    end
  end

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(ShopDomain))
    :ok
  end

  defp intents(module), do: Declaration.build(module, recipes: []).intents

  test "only declared intents stay; a name-only one keeps its derived or recipe shape" do
    assert [:create, :pay, :export] = Enum.map(intents(OnlyDeclaredUI), & &1.name)

    derived = intents(ShopOrder)
    pay = Enum.find(intents(OnlyDeclaredUI), &(&1.name == :pay))
    assert pay.target == Enum.find(derived, &(&1.name == :pay)).target
    assert pay.source == :declared
  end

  test "the default merges declared intents over derived and recipe ones" do
    names = Enum.map(intents(MergedUI), & &1.name)

    assert :export in names
    assert Enum.all?([:create, :update, :destroy, :pay, :ship], &(&1 in names))
  end

  test "a declared target replaces the lower layer's action; a name-only intent keeps it" do
    by_name = Map.new(intents(MergedUI), &{&1.name, &1})

    assert %{target: {:event, "quick_create"}, action: nil} = by_name.create
    assert %{target: {:ash_action, :ship}, action: :ship} = by_name.destroy
    assert %{action: :pay} = Enum.find(intents(OnlyDeclaredUI), &(&1.name == :pay))
  end

  test "the shell screen of a declared module offers only its intents" do
    order = Ash.create!(ShopOrder, %{number: "A-1"}, domain: ShopDomain)

    {_live_view, socket} = ScreenTest.visit(Router, "/declared/shop_orders/#{order.id}")
    names = Enum.map(socket.assigns.ash_sdui_view.intents, & &1.name)

    assert names == [:create, :pay, :export]
  end
end
