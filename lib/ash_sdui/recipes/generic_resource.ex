defmodule AshSDUI.Recipes.GenericResource do
  @moduledoc """
  Built-in generic recipe for Ash-backed views.

  This recipe emits semantic SDUI nodes instead of DaisyUI-specific markup. A
  renderer or application can map these component names to DaisyUI, custom app
  components, or another design system.
  """

  @behaviour AshSDUI.LayoutRecipe

  alias AshSDUI.Layout.Builder
  alias AshSDUI.View

  @impl true
  def to_layout(%View{} = view, opts) do
    recipe_overrides = view.assigns[:recipe_overrides] || %{}
    view_override = Map.get(recipe_overrides, :view, %{})

    Builder.node(Map.get(view_override, :component, "AshSDUI.GenericView@v1"),
      id: root_id(view),
      static_props: Map.merge(view_props(view, opts), Map.get(view_override, :props, %{})),
      children: children(view, recipe_overrides, opts)
    )
  end

  defp children(%View{mode: mode} = view, recipe_overrides, opts) when mode in [:new, :edit] do
    [
      runtime_banner(view, recipe_overrides, opts),
      intent_bar(view, recipe_overrides, opts, 0),
      content_node(view, recipe_overrides, opts, "AshSDUI.RecordForm@v1", 1)
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp children(%View{mode: :index} = view, recipe_overrides, opts) do
    [
      runtime_banner(view, recipe_overrides, opts),
      intent_bar(view, recipe_overrides, opts, 0),
      content_node(view, recipe_overrides, opts, "AshSDUI.RecordList@v1", 1)
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp children(%View{} = view, recipe_overrides, opts) do
    [
      runtime_banner(view, recipe_overrides, opts),
      intent_bar(view, recipe_overrides, opts, 0),
      content_node(view, recipe_overrides, opts, "AshSDUI.RecordDetail@v1", 1)
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp runtime_banner(view, recipe_overrides, opts) do
    override = Map.get(recipe_overrides, :banner, %{})

    unless Map.get(override, :skip?, false) do
      Builder.node(Map.get(override, :component, "AshSDUI.RuntimeBanner@v1"),
        id: "#{root_id(view)}-banner",
        region: :banner,
        # Ahead of the toolbar so pending/offline/error state reads first.
        order: Map.get(override, :order, -1),
        static_props:
          shared_props(view, opts)
          |> Map.merge(Map.get(override, :props, %{}))
      )
    end
  end

  defp intent_bar(view, recipe_overrides, opts, order) do
    override = Map.get(recipe_overrides, :toolbar, %{})

    unless Map.get(override, :skip?, false) do
      Builder.node(Map.get(override, :component, "AshSDUI.IntentBar@v1"),
        id: "#{root_id(view)}-intents",
        region: :toolbar,
        order: Map.get(override, :order, order),
        static_props:
          shared_props(view, opts)
          |> Map.merge(%{
            intents: view.intents,
            subject: primary_record(view, opts)
          })
          |> Map.merge(Map.get(override, :props, %{}))
      )
    end
  end

  defp content_node(view, recipe_overrides, opts, component, order) do
    override = Map.get(recipe_overrides, :content, %{})

    Builder.node(Map.get(override, :component, component),
      id: "#{root_id(view)}-content",
      region: :content,
      order: Map.get(override, :order, order),
      subject_resource: view.resource,
      static_props:
        content_props(view, opts)
        |> Map.merge(Map.get(override, :props, %{}))
    )
  end

  defp view_props(view, opts) do
    shared_props(view, opts)
    |> Map.merge(%{
      resource: inspect(view.resource),
      mode: view.mode,
      recipe: view.recipe,
      title: view.assigns[:title],
      empty_state_title: view.assigns[:empty_state],
      empty_state_body: view.assigns[:empty_state_body]
    })
  end

  defp content_props(view, opts) do
    shared_props(view, opts)
    |> Map.merge(%{
      resource: inspect(view.resource),
      mode: view.mode,
      title: view.assigns[:title],
      empty_title: view.assigns[:empty_state],
      empty_body: view.assigns[:empty_state_body],
      fields: view.fields,
      intents: view.intents,
      records: primary_collection(view, opts),
      subject: primary_record(view, opts),
      form: opts[:form]
    })
  end

  defp shared_props(view, opts) do
    %{
      view: view,
      ui: view.ui,
      action: view.action,
      bindings: opts[:bindings] || %{},
      state: opts[:state] || view.state,
      # Pass the `%Context{}` through rather than flattening it: flattening
      # dropped `actor` (and `domain`), which components and checks need. Every
      # consumer uses dot access, which works the same on the struct.
      context: opts[:context] || view.context
    }
  end

  defp primary_collection(view, opts) do
    bindings = opts[:bindings] || %{}

    view.bindings
    |> Enum.find(& &1.many?)
    |> then(fn
      nil -> nil
      binding -> Map.get(bindings, binding.name)
    end)
  end

  defp primary_record(view, opts) do
    bindings = opts[:bindings] || %{}

    view.bindings
    |> Enum.find(&(not &1.many?))
    |> then(fn
      nil -> nil
      binding -> Map.get(bindings, binding.name)
    end)
  end

  defp root_id(%View{resource: resource, mode: mode}) do
    resource
    |> Module.split()
    |> List.last()
    |> Macro.underscore()
    |> then(&"#{&1}-#{mode}")
  end
end
