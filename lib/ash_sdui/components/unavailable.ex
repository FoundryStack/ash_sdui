defmodule AshSDUI.Components.Unavailable do
  @moduledoc """
  Wraps a disabled control in a tooltip with the reason it cannot run, for
  intents and grid actions alike (`AshSDUI.Availability`). The control itself
  carries `disabled` and `data-disabled-reason`.
  """

  use Phoenix.Component

  attr(:reason, :string, required: true)
  attr(:rest, :global)
  slot(:inner_block, required: true)

  def tip(assigns) do
    ~H"""
    <span class="tooltip tooltip-bottom" data-tip={@reason} {@rest}>{render_slot(@inner_block)}</span>
    """
  end
end
