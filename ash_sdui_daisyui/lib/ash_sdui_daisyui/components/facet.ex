defmodule AshSDUIDaisyUI.Components.Facet do
  @moduledoc """
  A set of counted, independently toggleable values or a single-choice field.
  The host supplies localized text, event name, target and optional styling.
  Count zero is still an available choice so a filter can always be removed.
  """
  use Phoenix.Component

  attr(:field, :any, required: true)
  attr(:label, :string, required: true)
  attr(:options, :list, required: true)
  attr(:counts, :map, required: true)
  attr(:selected, :list, required: true)
  attr(:target, :any, default: nil)
  attr(:event, :string, default: "facet")
  attr(:class, :string, default: "flex flex-wrap gap-1")
  attr(:button_class, :string, default: "btn btn-sm aria-pressed:btn-active")

  def choices(assigns) do
    ~H"""
    <div role="group" aria-label={@label} class={@class} data-field={@field}>
      <span>{@label}</span>
      <button
        :for={{id, caption} <- @options}
        type="button"
        class={@button_class}
        phx-click={@event}
        phx-target={@target}
        phx-value-field={@field}
        phx-value-choice={id}
        aria-pressed={to_string(id in @selected)}
      >
        {caption}<b>{Map.get(@counts, id, 0)}</b>
      </button>
    </div>
    """
  end

  attr(:name, :string, required: true)
  attr(:label, :string, required: true)
  attr(:options, :list, required: true)
  attr(:value, :string, default: nil)
  attr(:empty, :string, required: true)
  attr(:class, :string, default: "select select-sm")

  def select(assigns) do
    ~H"""
    <label>
      {@label}
      <select name={@name} aria-label={@label} data-applied={!is_nil(@value)} class={@class}>
        <option value="" selected={is_nil(@value)}>{@empty}</option>
        <option :for={{id, caption} <- @options} value={id} selected={@value == id}>{caption}</option>
      </select>
    </label>
    """
  end
end
