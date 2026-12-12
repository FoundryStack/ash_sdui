defmodule AshSDUI.RuntimeBannerTest do
  @moduledoc """
  The pending/offline/error banner was private to `LiveResource.Render`, so it
  appeared on the default path only. It is now a registered component emitted
  into a `:banner` region, which the tree path renders too.
  """
  use ExUnit.Case, async: false

  import Phoenix.LiveViewTest

  alias AshSDUI.Components.RuntimeBanner

  setup do
    AshSDUI.Cache.start_link()
    :ok
  end

  defp view(state) do
    %AshSDUI.View{
      resource: __MODULE__,
      ui: nil,
      action: :read,
      mode: :show,
      name: :show,
      fields: [],
      intents: [],
      nested_forms: [],
      bindings: [],
      assigns: %{},
      state: state,
      context: %AshSDUI.Context{}
    }
  end

  defp render_via_tree(view) do
    tree =
      view
      |> AshSDUI.Recipes.GenericResource.to_layout(state: view.state)
      |> AshSDUI.Layout.Builder.to_tree()

    render_component(&AshSDUI.Components.SDUIRoot.render/1, %{
      tree: tree,
      view: view,
      state: view.state,
      context: view.context
    })
  end

  test "renders nothing when there is no runtime state to report" do
    html = render_component(&RuntimeBanner.render/1, %{state: nil})

    refute html =~ "runtime-banner"
  end

  test "reports pending updates, pluralised" do
    assert render_component(&RuntimeBanner.render/1, %{state: %{pending: %{save: true}}}) =~
             "1 update is syncing."

    assert render_component(&RuntimeBanner.render/1, %{
             state: %{pending: %{save: true, sync: true}}
           }) =~
             "2 updates are syncing."
  end

  test "reports offline mode" do
    html = render_component(&RuntimeBanner.render/1, %{state: %{offline: true}})

    assert html =~ "Working offline."
  end

  test "reports the last error" do
    html =
      render_component(&RuntimeBanner.render/1, %{state: %{errors: %{save: %{reason: "boom"}}}})

    assert html =~ "boom"
  end

  test "shows a plain message for a failed save, not the raw reason" do
    html =
      render_component(&RuntimeBanner.render/1, %{
        state: %{errors: %{save: %{reason: :validation_error}}}
      })

    assert html =~ "Not saved. Check the highlighted fields."
    refute html =~ "validation_error"
  end

  test "shows a generic message for reasons that are not strings" do
    html =
      render_component(&RuntimeBanner.render/1, %{
        state: %{errors: %{delete: %{reason: {:error, %RuntimeError{message: "db down"}}}}}
      })

    assert html =~ "Something went wrong. Try again."
    refute html =~ "RuntimeError"
  end

  test "the tree path renders the banner" do
    html = render_via_tree(view(%{pending: %{save: true, sync: true}}))

    assert html =~ "2 updates are syncing."
  end

  test "the banner node can be skipped via recipe overrides" do
    view = view(%{pending: %{save: true, sync: true}})
    view = %{view | assigns: %{recipe_overrides: %{banner: %{skip?: true}}}}

    refute render_via_tree(view) =~ "2 updates are syncing."
  end
end
