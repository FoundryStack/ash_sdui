defmodule AshSDUI.RecordFormFooterTest do
  @moduledoc """
  The Save button used to live in `LiveResource.Render.render_form/1` as a
  hardcoded `<:footer>` slot. The tree path never passes slots, so a
  `layout: :sdui` form rendered a `<form>` with no way to submit it.

  It now lives in `RecordForm` itself, suppressed when a caller supplies its
  own footer, so both render paths agree.
  """
  use ExUnit.Case, async: false

  import Phoenix.LiveViewTest

  alias AshSDUI.Components.RecordForm

  defp form, do: Phoenix.Component.to_form(%{}, as: :record)

  defp submit_count(html), do: length(Regex.scan(~r/type="submit"/, html))

  defp base_assigns(extra \\ %{}) do
    Map.merge(
      %{form: form(), ui: nil, action: :update, fields: []},
      extra
    )
  end

  test "renders a default submit button" do
    html = render_component(&RecordForm.render/1, base_assigns())

    assert submit_count(html) == 1
    assert html =~ "Save"
  end

  test "submit_label overrides the button text" do
    html = render_component(&RecordForm.render/1, base_assigns(%{submit_label: "Create"}))

    assert html =~ "Create"
    refute html =~ ">Save<"
  end

  test "show_default_footer: false suppresses the button" do
    html = render_component(&RecordForm.render/1, base_assigns(%{show_default_footer: false}))

    assert submit_count(html) == 0
  end

  test "a caller-supplied footer replaces the default rather than adding to it" do
    html =
      render_component(&RecordForm.render/1, %{
        form: form(),
        ui: nil,
        action: :update,
        fields: [],
        footer: [
          %{
            __slot__: :footer,
            inner_block: fn _, _ ->
              Phoenix.HTML.raw(~s(<button type="submit">Custom</button>))
            end
          }
        ]
      })

    assert submit_count(html) == 1
    assert html =~ "Custom"
  end

  test "the tree path produces a submittable form" do
    view = %AshSDUI.View{
      resource: __MODULE__,
      ui: nil,
      action: :update,
      mode: :edit,
      name: :edit,
      fields: [],
      intents: [],
      nested_forms: [],
      bindings: [],
      assigns: %{},
      state: nil,
      context: %AshSDUI.Context{}
    }

    tree =
      view
      |> AshSDUI.Recipes.GenericResource.to_layout(form: form())
      |> AshSDUI.Layout.Builder.to_tree()

    html =
      render_component(&AshSDUI.Components.SDUIRoot.render/1, %{
        tree: tree,
        view: view,
        context: view.context
      })

    assert html =~ "<form"
    assert submit_count(html) == 1
  end
end
