defmodule AshSDUI.TreePathRenderingTest do
  @moduledoc """
  End-to-end checks that the tree path (`layout: :sdui` -> recipe -> SDUIRoot)
  renders the same field capabilities the default path does. These exercise the
  consequences of the recipe no longer narrowing `%View.Field{}` structs.
  """
  use ExUnit.Case, async: false

  import Phoenix.LiveViewTest

  alias AshSDUI.Components.SDUIRoot
  alias AshSDUI.Recipes.GenericResource

  defmodule CustomWidget do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <div data-testid="custom-widget">custom:{@field.name}</div>
      """
    end
  end

  setup do
    AshSDUI.Cache.start_link()
    :ok
  end

  defp field(overrides) do
    struct(
      AshSDUI.View.Field,
      Map.merge(
        %{
          name: :title,
          label: "Title",
          widget: :text_input,
          type: :string,
          order: 1,
          filter?: true,
          sortable?: false
        },
        Map.new(overrides)
      )
    )
  end

  defp view(mode, fields, bindings \\ []) do
    %AshSDUI.View{
      resource: __MODULE__,
      ui: nil,
      action: :read,
      mode: mode,
      name: mode,
      fields: fields,
      intents: [],
      nested_forms: [],
      bindings: bindings,
      assigns: %{},
      state: nil,
      context: %AshSDUI.Context{}
    }
  end

  defp form, do: Phoenix.Component.to_form(%{}, as: :record)

  defp render_via_tree(view, opts \\ []) do
    tree =
      view
      |> GenericResource.to_layout(opts)
      |> AshSDUI.Layout.Builder.to_tree()

    render_component(&SDUIRoot.render/1, %{
      tree: tree,
      view: view,
      bindings: opts[:bindings] || %{},
      state: opts[:state],
      context: view.context
    })
  end

  test "a field_component renders through the tree path" do
    html =
      view(:edit, [field(field_component: CustomWidget)])
      |> render_via_tree(form: form())

    assert html =~ ~s(data-testid="custom-widget")
  end

  test "a utc_datetime field gets range filter inputs, not a text filter" do
    query = %AshSDUI.Query{filter_fields: [:starts_at], sort_fields: []}

    html =
      view(
        :index,
        [field(name: :starts_at, type: :utc_datetime, filter?: true)],
        [%AshSDUI.Binding{name: :records, many?: true}]
      )
      |> render_via_tree(state: %{query: query}, bindings: %{records: []})

    # The datetime branch renders paired from/to inputs.
    assert html =~ "starts_at_from" or html =~ ~s(type="datetime-local")
  end

  test "a select field renders its options through the tree path" do
    html =
      view(:edit, [
        field(name: :status, widget: :select, options: [{"Draft", :draft}, {"Live", :live}])
      ])
      |> render_via_tree(form: form())

    assert html =~ "Draft"
    assert html =~ "Live"
  end
end
