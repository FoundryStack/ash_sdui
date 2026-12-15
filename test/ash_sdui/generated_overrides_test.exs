defmodule AshSDUI.GeneratedOverridesTest do
  # FR-DS-40: every semantic block of a generated screen (list, card, form, intent bar,
  # runtime banner, selection bar, intent dialog) resolves through the registry, so a host
  # that registers its own component for a built-in name sees it on derived screens too.
  use ExUnit.Case, async: false

  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopOrder

  defmodule HostBanner do
    use Phoenix.Component
    def render(assigns), do: ~H(<div data-host="banner"></div>)
  end

  defmodule HostDialog do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <div data-host="dialog" data-open={to_string(@dialog != nil)}></div>
      """
    end
  end

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/ovr" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain)
    end
  end

  setup do
    AshSDUI.Cache.start_link()
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(ShopDomain))
    previous = :persistent_term.get({AshSDUI.Registry, :overrides}, %{})

    on_exit(fn ->
      :persistent_term.put({AshSDUI.Registry, :overrides}, previous)

      if :ets.whereis(:ash_sdui_registry_ets) != :undefined do
        :ets.delete_all_objects(:ash_sdui_registry_ets)
      end
    end)

    meta = %{fragment: "", subject_types: []}
    AshSDUI.Registry.register("AshSDUI.RuntimeBanner@v1", HostBanner, meta)
    AshSDUI.Registry.register("AshSDUI.IntentDialog@v1", HostDialog, meta)
    %{order: Ash.create!(ShopOrder, %{number: "A-1"}, domain: ShopDomain)}
  end

  defp html(path) do
    {live_view, socket} = ScreenTest.visit(Router, path)
    ScreenTest.render(live_view, socket)
  end

  test "list, card and form draw the host banner and dialog", %{order: order} do
    for path <- ["/ovr/shop_orders", "/ovr/shop_orders/#{order.id}", "/ovr/shop_orders/new"] do
      html = html(path)
      assert html =~ ~s(data-host="banner"), path
      assert html =~ ~s(data-host="dialog" data-open="false"), path
    end
  end

  test "without an override the built-in components draw" do
    :persistent_term.put({AshSDUI.Registry, :overrides}, %{})

    refute html("/ovr/shop_orders") =~ "data-host"
  end
end
