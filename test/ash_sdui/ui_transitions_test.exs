defmodule AshSDUI.UiTransitionsTest do
  # FR-DS-35: `ui_transitions` chooses the state machine transitions a declared screen offers
  # and their placement; on the card only the transitions allowed from the record's state
  # are offered, and pressing one runs it.
  use ExUnit.Case, async: false

  alias AshSDUI.Declaration
  alias AshSDUI.ScreenTest
  alias AshSDUI.ScreenTest.Buttons
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopOrder

  defmodule DocumentUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.ShopOrder)
      intents(:declared)
      ui_transitions(only: [:pay, :ship], placement: :toolbar, style: :primary)
    end
  end

  defmodule PayOnlyUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.ShopOrder)
      ui_transitions(except: [:ship])
    end
  end

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/docs" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain,
        ui: %{AshSDUI.TestFixtures.ShopOrder => AshSDUI.UiTransitionsTest.DocumentUI}
      )
    end
  end

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(ShopDomain))
    :ok
  end

  defp intents(module), do: Declaration.build(module, recipes: []).intents
  defp by_name(module, name), do: Enum.find(intents(module), &(&1.name == name))

  test "the chosen transitions stay under intents :declared with the given placement" do
    assert [:pay, :ship] = Enum.map(intents(DocumentUI), & &1.name)

    assert %{placement: :toolbar, style: :primary, source: :declared, target: {:ash_action, :pay}} =
             by_name(DocumentUI, :pay)

    assert %{visible_when: {:record, :state, [:pending]}} = by_name(DocumentUI, :pay)
  end

  test "except: drops a transition and keeps the other intents" do
    assert by_name(PayOnlyUI, :ship) == nil
    assert %{placement: :row} = by_name(PayOnlyUI, :pay)
    assert by_name(PayOnlyUI, :update)
  end

  test "the card offers only the transitions allowed from the record's state, and runs them" do
    order = Ash.create!(ShopOrder, %{number: "A-1"}, domain: ShopDomain)
    path = "/docs/shop_orders/#{order.id}"
    [pay, ship] = Enum.map([:pay, :ship], &AshSDUI.Intent.data_action(&1, DocumentUI))

    {live_view, socket} = ScreenTest.visit(Router, path)
    html = ScreenTest.render(live_view, socket)
    assert Buttons.find(html, pay)
    refute Buttons.find(html, ship)

    {{:ok, _socket}, called} =
      Buttons.actions_called([ShopDomain], fn -> Buttons.press(live_view, socket, pay) end)

    assert {ShopOrder, :pay} in called
    assert Ash.get!(ShopOrder, order.id, domain: ShopDomain).state == :paid

    {live_view, socket} = ScreenTest.visit(Router, path)
    html = ScreenTest.render(live_view, socket)
    refute Buttons.find(html, pay)
    assert Buttons.find(html, ship)
  end

  test "only: naming an action the resource does not have fails to compile" do
    stderr =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        Code.compile_string("""
        defmodule AshSDUI.UiTransitionsTest.BadUI do
          use AshSDUI.Resource.Standalone

          sdui do
            for_resource(AshSDUI.TestFixtures.ShopOrder)
            ui_transitions(only: [:sail])
          end
        end
        """)
      end)

    assert stderr =~ "ui intent/action `:sail` is not defined"
  end
end
