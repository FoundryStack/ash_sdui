defmodule AshSDUI.ShellAreasTest do
  # FR-DS-31: menu areas are data - order, title, description and a state per actor
  # (shown, hidden, locked with a note); a locked area's screens show its page instead,
  # checked on the server at every navigation. Its texts go through gettext (item 10).
  use ExUnit.Case, async: false

  alias AshSDUI.Paths
  alias AshSDUI.ScreenTest
  alias AshSDUI.Shell.Layer
  alias AshSDUI.Shell.Navigation
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopShipment

  defmodule States do
    @moduledoc false
    use Phoenix.Component

    def state(:logistics, _context), do: {:locked, "Module not purchased"}
    def state(:crm, _context), do: :hidden
    def state(_area, _context), do: :ok

    def wrap(assigns) do
      ~H"""
      <div id="app-menu">
        <a :for={section <- @ash_sdui_menu} href={section.path}>{section.title}</a>
      </div>
      {render_slot(@inner_block)}
      """
    end
  end

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/areas" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain,
        screens: %{
          AshSDUI.TestFixtures.ShopShipment => [area: :logistics],
          AshSDUI.TestFixtures.ShopCustomer => [area: :crm]
        },
        areas: [
          production: [title: "Production", description: "Plans and work orders."],
          logistics: [title: "Logistics", description: "Shipments and carriers."],
          crm: [title: "Clients"]
        ],
        area_state: {AshSDUI.ShellAreasTest.States, :state}
      )
    end
  end

  defmodule LayoutRouter do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/wrapped" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain,
        layout: {AshSDUI.ShellAreasTest.States, :wrap}
      )
    end
  end

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(ShopDomain))
    :ok
  end

  defp config, do: hd(Paths.configs(Router))

  test "listed areas come first in their order, empty ones included; states apply" do
    assert [
             %{key: "production", title: "Production", state: :ok, items: []},
             %{key: "logistics", state: {:locked, "Module not purchased"}, items: []},
             %{key: "shop_domain", area: ShopDomain, state: :ok, items: [_ | _]}
           ] = Navigation.menu(config(), %{actor: %{id: 1}})

    assert [%{key: "production"}, %{key: "logistics", items: [_]}, %{key: "crm"}, _domain] =
             Navigation.sections(config())

    assert Navigation.area_path(config(), :logistics) == "/areas/_area/logistics"
  end

  test "an area without screens opens its page with an empty state" do
    {live_view, socket} = ScreenTest.visit(Router, "/areas/_area/production")

    assert %Layer{kind: :area, area: :production} = socket.assigns.ash_sdui_top
    assert socket.assigns.page_title == "Production"

    html = ScreenTest.render(live_view, socket)
    assert html =~ "Plans and work orders."
    assert html =~ "There are no screens in this section yet."
  end

  test "a locked area's screen shows the area page and reads no data" do
    Ash.create!(ShopShipment, %{}, domain: ShopDomain)

    {live_view, socket} = ScreenTest.visit(Router, "/areas/shop_shipments")

    assert %Layer{kind: :area, area: :logistics} = socket.assigns.ash_sdui_top
    assert socket.assigns.records == nil
    assert socket.assigns.ash_sdui_resource == nil

    html = ScreenTest.render(live_view, socket)
    assert html =~ "Module not purchased"
    assert html =~ "Shipments and carriers."
    refute html =~ "There are no screens"
  end

  test "a hidden area has no section and its paths are not found" do
    for path <- ["/areas/shop_customers", "/areas/_area/crm"] do
      assert_raise AshSDUI.Shell.NotFoundError, fn -> ScreenTest.visit(Router, path) end
    end
  end

  describe "texts through gettext (item 10)" do
    setup do
      on_exit(fn ->
        Application.delete_env(:ash_sdui, :gettext)
        Gettext.put_locale("en")
      end)
    end

    test "the shell's own texts follow the session locale" do
      Application.put_env(:ash_sdui, :gettext, AshSDUI.TestGettext)

      {live_view, socket} =
        ScreenTest.visit(Router, "/areas/_area/production", %{"locale" => "ru"})

      html = ScreenTest.render(live_view, socket)
      assert html =~ "В этом разделе пока нет экранов."
      refute html =~ "There are no screens"
    end

    test "titles and descriptions given as data go through the app backend" do
      Application.put_env(:ash_sdui, :gettext, AshSDUI.TestLabelGettext)

      {live_view, socket} =
        ScreenTest.visit(Router, "/areas/_area/production", %{"locale" => "ru"})

      assert socket.assigns.page_title == "Производство"
      assert ScreenTest.render(live_view, socket) =~ "Планы и заказы-наряды."

      assert %{title: "Производство"} =
               Enum.find(Navigation.sections(config()), &(&1.key == "production"))
    end
  end

  test "with layout: the application's layout draws the menu, the shell draws none" do
    {live_view, socket} = ScreenTest.visit(LayoutRouter, "/wrapped/shop_orders")
    html = ScreenTest.render(live_view, socket)

    assert html =~ ~s(<a href="/wrapped/_area/shop_domain">Shop domain</a>)
    refute html =~ "ash-sdui-menu"
  end
end
