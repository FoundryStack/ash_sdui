defmodule AshSDUIDaisyUI.Semantic do
  @moduledoc """
  Default daisyUI rendering for the semantic nodes ash_sdui emits.

  Each module here claims a core node name (`"AshSDUI.RecordList@v1"`, ...)
  with precedence `10` over the core module, so layouts, recipes, and
  generated `AshSDUI.LiveResource` screens render through kit components as
  soon as the kit is a dependency. Remove the dependency and core rendering
  returns; there is no flag.

  Behavior (which intents show, how a status maps to a variant, list query
  state) stays in core and is called from here; the kit only owns markup.
  Nodes the kit does not claim (`SelectionBar`, `StreamList`, `GenericView`)
  keep their core renderer.
  """

  @precedence 10

  @doc "The precedence kit renderers claim core node names with."
  def precedence, do: @precedence

  @doc "Every semantic renderer in the kit."
  def modules do
    [
      AshSDUIDaisyUI.Semantic.ActivityFeed,
      AshSDUIDaisyUI.Semantic.EmptyState,
      AshSDUIDaisyUI.Semantic.IntentBar,
      AshSDUIDaisyUI.Semantic.MetricGrid,
      AshSDUIDaisyUI.Semantic.RecordDetail,
      AshSDUIDaisyUI.Semantic.RecordForm,
      AshSDUIDaisyUI.Semantic.RecordList,
      AshSDUIDaisyUI.Semantic.StatusBadge
    ]
  end

  defmacro __using__(opts) do
    name = Keyword.fetch!(opts, :name)
    precedence = @precedence

    quote do
      use Phoenix.Component

      import AshSDUIDaisyUI.Semantic, only: [defaults: 2]

      def __ash_sdui_component_name__, do: unquote(name)
      def __ash_sdui_fragment__, do: ""
      def __ash_sdui_subject_types__, do: []
      def __ash_sdui_precedence__, do: unquote(precedence)
    end
  end

  @doc """
  Fills missing assigns with the core contract's defaults. Renderers are
  called directly by `SDUIRoot` and the registry dispatch, so they do not
  rely on call-site attr defaults.
  """
  def defaults(assigns, defaults) do
    assigns = Map.put_new(assigns, :__changed__, nil)

    Enum.reduce(defaults, assigns, fn {key, value}, acc ->
      Phoenix.Component.assign_new(acc, key, fn -> value end)
    end)
  end
end
