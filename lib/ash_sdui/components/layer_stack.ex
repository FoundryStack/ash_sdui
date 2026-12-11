defmodule AshSDUI.Components.LayerStack do
  @moduledoc """
  Renders the shell's layer stack in a presentation (FR-DS-17).

  The layers are the same data in every presentation. Only the wrapping
  changes:

  | Presentation | Ancestors rendered | Top layer |
  | --- | --- | --- |
  | `:stack` | none (titles as links) | full width |
  | `:panes` | the parent | beside the parent |
  | `:drawer` | the parent | a drawer over the parent |
  | `:miller` | the last two | a column after them |
  | `:panorama` | all | the last panel of a horizontal strip |

  Ancestors are inert context: their links patch, but they take no input.
  """

  use Phoenix.Component

  attr(:presentation, :atom, default: :stack)
  attr(:ancestors, :list, default: [], doc: "maps with `:layer`, `:assigns`, `:title`, `:path`")
  slot(:top, required: true)

  def render(assigns) do
    assigns = assign(assigns, :shown, shown(assigns.presentation, assigns.ancestors))

    ~H"""
    <div class={["ash-sdui-layers", wrapper_class(@presentation)]} data-presentation={@presentation}>
      <nav :if={@presentation == :stack and @ancestors != []} class="flex flex-wrap gap-2 text-sm">
        <.link :for={ancestor <- @ancestors} patch={ancestor.path} class="link link-hover">
          {ancestor.title || ancestor.path}
        </.link>
      </nav>
      <section
        :for={ancestor <- @shown}
        class={["ash-sdui-layer ash-sdui-ancestor", panel_class(@presentation)]}
        data-layer-path={ancestor.path}
        inert
      >
        <h2 :if={ancestor.title} class="text-sm font-semibold opacity-70">
          <.link patch={ancestor.path}>{ancestor.title}</.link>
        </h2>
        {AshSDUI.Shell.render_layer(ancestor.layer, ancestor.assigns)}
      </section>
      <section class={["ash-sdui-layer ash-sdui-top", top_class(@presentation)]} data-layer="top">
        {render_slot(@top)}
      </section>
    </div>
    """
  end

  defp shown(:stack, _ancestors), do: []

  defp shown(presentation, ancestors) when presentation in [:panes, :drawer],
    do: Enum.take(ancestors, -1)

  defp shown(:miller, ancestors), do: Enum.take(ancestors, -2)
  defp shown(:panorama, ancestors), do: ancestors
  defp shown(_presentation, _ancestors), do: []

  defp wrapper_class(:stack), do: "space-y-4"
  defp wrapper_class(:panes), do: "grid grid-cols-2 gap-6"
  defp wrapper_class(:drawer), do: "relative"
  defp wrapper_class(:miller), do: "grid grid-flow-col auto-cols-fr gap-4 divide-x"
  defp wrapper_class(:panorama), do: "flex gap-8 overflow-x-auto snap-x"
  defp wrapper_class(_presentation), do: "space-y-4"

  defp panel_class(:panorama), do: "min-w-[32rem] snap-start opacity-80"
  defp panel_class(:drawer), do: "opacity-60"
  defp panel_class(_presentation), do: "min-w-0 opacity-80"

  defp top_class(:drawer),
    do: "absolute inset-y-0 right-0 w-1/2 bg-base-100 shadow-xl p-4 overflow-y-auto"

  defp top_class(:panorama), do: "min-w-[32rem] snap-start"
  defp top_class(_presentation), do: "min-w-0"
end
