defmodule AshSDUIDaisyUI.Semantic.MetricGrid do
  @moduledoc "`AshSDUI.MetricGrid@v1` as daisyUI `stats`."

  use AshSDUIDaisyUI.Semantic, name: "AshSDUI.MetricGrid@v1"

  alias AshSDUIDaisyUI.Components.DataDisplay

  def render(assigns) do
    assigns = defaults(assigns, metrics: nil, bound_value: nil, class: nil)

    metrics =
      Enum.map(assigns.metrics || List.wrap(assigns.bound_value), fn metric ->
        %{
          title: Map.get(metric, :label),
          value: Map.get(metric, :value),
          desc: Map.get(metric, :hint)
        }
      end)

    assigns = assign(assigns, :items, metrics)

    ~H"""
    <DataDisplay.stat
      items={@items}
      direction="vertical"
      class={["w-full lg:stats-horizontal border border-base-300 bg-base-100", @class]}
      data-testid="metric-grid"
    />
    """
  end
end
