defmodule AshSDUIDaisyUI.CatalogTest do
  # One render test per catalog entry, derived from the catalog: a new row is
  # covered without writing a test.
  use ExUnit.Case, async: true

  doctest AshSDUIDaisyUI.Catalog

  alias AshSDUIDaisyUI.{Catalog, Components}

  defp html(rendered), do: rendered |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()

  defp has_class?(output, class) do
    Regex.match?(~r/class="(?:[^"]*\s)?#{Regex.escape(class)}(?:\s[^"]*)?"/, output)
  end

  for entry <- Catalog.entries() do
    @entry entry

    test "#{entry.component_name} is registered and renders its example" do
      assert {:ok, %{module: module}} = AshSDUI.Registry.lookup(@entry.component_name)
      assert module == @entry.sdui_module

      output = html(module.render(Map.put(@entry.example, :__changed__, nil)))

      assert has_class?(output, @entry.class),
             "expected class #{@entry.class} in #{output}"

      facade = html(apply(Components, @entry.name, [Map.put(@entry.example, :__changed__, nil)]))
      assert facade == output
    end
  end

  test "the catalog covers every daisyUI 5 component the kit promises" do
    names = Enum.map(Catalog.entries(), & &1.name)

    for name <-
          ~w(button dropdown modal swap theme_controller accordion avatar badge card carousel chat
             collapse countdown diff kbd list stat status table timeline breadcrumbs dock link menu
             navbar pagination steps tab alert loading progress radial_progress skeleton toast
             tooltip calendar checkbox fieldset file_input filter label radio range rating select
             input textarea toggle validator divider drawer footer hero indicator join mask stack
             mockup_browser mockup_code mockup_phone mockup_window)a do
      assert name in names, "missing #{name}"
    end

    assert length(names) == length(Enum.uniq(names))
  end

  test "modifier values are derived from the literal class names" do
    assert Catalog.modifier_classes(:button, %{color: :error, style: ["outline", "soft"]}) ==
             ["btn-error", "btn-outline", "btn-soft"]

    assert Catalog.modifier_class(:mask, :shape, "hexagon-2") == "mask-hexagon-2"
    assert Catalog.modifier_class(:chat, :color, "primary") == "chat-bubble-primary"
    assert Catalog.modifier_class(:card, :layout, "side") == "card-side"
    assert Catalog.modifier_class(:card, :layout, "image-full") == "image-full"
    assert Catalog.modifier_classes(:button, %{color: "chartreuse"}) == []
  end

  test "an SDUI layout node can name any kit component and nest children by region" do
    alias AshSDUI.Layout.Builder

    tree =
      "DaisyUI.Card@v1"
      |> Builder.node(
        static_props: %{title: "Revenue", style: "border"},
        children: [
          Builder.node("DaisyUI.Stat@v1",
            id: "stat",
            static_props: %{items: [%{title: "MRR", value: "$12K"}]}
          ),
          Builder.node("DaisyUI.Button@v1",
            id: "more",
            region: :actions,
            static_props: %{text: "Details", style: "ghost"}
          )
        ]
      )
      |> Builder.to_tree()

    output = html(AshSDUI.Components.SDUIRoot.render(%{tree: tree, __changed__: nil}))

    assert has_class?(output, "card")
    assert output =~ ~s(class="card-title")
    assert output =~ "Revenue"
    assert has_class?(output, "stats")
    assert output =~ "MRR"
    assert output =~ ~r/class="card-actions[^"]*"[^>]*>\s*<button[^>]*class="btn btn-ghost"/
  end

  test "the gallery page lists every catalog component" do
    output = html(AshSDUIDaisyUI.Gallery.render(%{}))

    for entry <- Catalog.entries() do
      assert output =~ entry.component_name
    end
  end
end
