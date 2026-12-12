defmodule AshSDUIDaisyUI.Components.Feedback do
  @moduledoc """
  daisyUI feedback: alert, loading, progress, radial progress, skeleton,
  toast, tooltip.
  """

  use Phoenix.Component

  import AshSDUIDaisyUI.Helpers

  alias AshSDUIDaisyUI.Catalog

  @doc "`alert` with `role=\"alert\"`."
  def alert(assigns) do
    assigns = prepare(assigns, :alert, [:role])

    ~H"""
    <div role="alert" class={@classes} {@rest}>
      <span><.body slot={@inner_block} text={@text} nodes={@nodes} /></span>
    </div>
    """
  end

  @doc "`loading`: spinner by default."
  def loading(assigns) do
    assigns = assigns |> Map.put_new(:style, "spinner") |> prepare(:loading)

    ~H"""
    <span class={@classes} aria-busy="true" {@rest}></span>
    """
  end

  @doc "`progress`: `value` of `max` (100); no `value` renders indeterminate."
  def progress(assigns) do
    assigns = prepare(assigns, :progress, [:value, :max])
    assigns = assign(assigns, value: Map.get(assigns, :value), max: Map.get(assigns, :max, 100))

    ~H"""
    <progress class={["w-56" | @classes]} value={@value} max={@max} {@rest}></progress>
    """
  end

  @doc """
  `radial-progress`: `value` 0-100. The `--value` custom property is
  daisyUI's own API, not a color.
  """
  def radial_progress(assigns) do
    assigns = prepare(assigns, :radial_progress, [:value, :role])
    assigns = assign(assigns, :value, Map.get(assigns, :value, 0))

    ~H"""
    <div
      class={@classes}
      style={"--value:#{@value};"}
      aria-valuenow={@value}
      role="progressbar"
      {@rest}
    >
      <%= if @inner_block != [] or @text do %>
        <.body slot={@inner_block} text={@text} />
      <% else %>
        {@value}%
      <% end %>
    </div>
    """
  end

  @doc "`skeleton`: size it with `class`."
  def skeleton(assigns) do
    assigns = prepare(assigns, :skeleton)

    ~H"""
    <div class={@classes} {@rest}></div>
    """
  end

  @doc "`toast`: a stack of alerts; items take `text` and an alert `color`."
  def toast(assigns) do
    assigns = prepare(assigns, :toast)

    assigns =
      assign(assigns,
        items:
          Enum.map(items(assigns), fn item ->
            Map.put(item, :alert_class, Catalog.modifier_class(:alert, :color, item[:color]))
          end)
      )

    ~H"""
    <div class={@classes} {@rest}>
      <div :for={item <- @items} role="alert" class={["alert", item.alert_class]}>
        <span>{item.label}</span>
      </div>
      <.body slot={@inner_block} nodes={@nodes} />
    </div>
    """
  end

  @doc "`tooltip`: `tip` is the text shown; the body is the anchor."
  def tooltip(assigns) do
    assigns = prepare(assigns, :tooltip)
    assigns = assign(assigns, :tip, Map.get(assigns, :tip))

    ~H"""
    <div class={@classes} data-tip={@tip} {@rest}>
      <.body slot={@inner_block} text={@text} nodes={@nodes} />
    </div>
    """
  end
end
