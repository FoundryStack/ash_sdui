defmodule AshSDUI.FieldComponentsTest do
  # FR-DS-41: `config :ash_sdui, :field_components` maps a kind of field (relationship,
  # widget, type) to an input component for the whole application; a field's own
  # `field_component:` wins, and fields no entry matches keep the built-in input.
  use ExUnit.Case, async: false

  alias AshSDUI.FieldComponents
  alias AshSDUI.ScreenTest

  defmodule Reference do
    use Phoenix.Component

    def render(assigns), do: ~H(<span data-host="reference">{@field.name}</span>)
  end

  defmodule Text do
    use Phoenix.Component

    def render(assigns), do: ~H(<span data-host="text">{@field.name}</span>)
  end

  defmodule Own do
    use Phoenix.Component

    def render(assigns), do: ~H(<span data-host="own">{@field.name}</span>)
  end

  defmodule OrderUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.ShopOrder)
      ui_field(:number, field_component: AshSDUI.FieldComponentsTest.Own)
    end
  end

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/fc" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain)
    end

    scope "/own" do
      ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain,
        ui: %{AshSDUI.TestFixtures.ShopOrder => AshSDUI.FieldComponentsTest.OrderUI}
      )
    end
  end

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(AshSDUI.TestFixtures.ShopDomain))

    Application.put_env(:ash_sdui, :field_components, %{
      :relationship => Reference,
      {:type, Ash.Type.String} => Text
    })

    on_exit(fn -> Application.delete_env(:ash_sdui, :field_components) end)
  end

  defp html(path) do
    {live_view, socket} = ScreenTest.visit(Router, path)
    ScreenTest.render(live_view, socket)
  end

  test "relationship and type entries draw the application's inputs" do
    html = html("/fc/shop_orders/new")

    assert html =~ ~r/data-host="reference"[^>]*>\s*customer_id/
    assert html =~ ~r/data-host="text"[^>]*>\s*number/
  end

  test "a field's own field_component wins over the application map" do
    html = html("/own/shop_orders/new")

    assert html =~ ~r/data-host="own"[^>]*>\s*number/
    refute html =~ ~r/data-host="text"[^>]*>\s*number/
  end

  test "lookup order: own, relationship, widget, type; none without a map" do
    assert FieldComponents.for_field(%{field_component: Own, relationship: :x}) == Own
    assert FieldComponents.for_field(%{relationship: :x, type: Ash.Type.String}) == Reference
    assert FieldComponents.for_field(%{type: Ash.Type.Integer}) == nil

    Application.delete_env(:ash_sdui, :field_components)
    assert FieldComponents.for_field(%{type: Ash.Type.String}) == nil
  end
end
