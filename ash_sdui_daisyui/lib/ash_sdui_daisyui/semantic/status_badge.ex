defmodule AshSDUIDaisyUI.Semantic.StatusBadge do
  @moduledoc "`AshSDUI.StatusBadge@v1` as a daisyUI `badge`."

  use AshSDUIDaisyUI.Semantic, name: "AshSDUI.StatusBadge@v1"

  alias AshSDUIDaisyUI.Components.DataDisplay

  def render(assigns) do
    {status, variant} = AshSDUI.Components.StatusBadge.resolve(assigns)

    assigns =
      assigns
      |> defaults(class: nil)
      |> assign(status: to_string(status || "unknown"), color: color(variant))

    ~H"""
    <DataDisplay.badge
      color={@color}
      style="outline"
      class={["font-medium uppercase tracking-widest", @class]}
      data-testid="status-badge"
    >
      {@status}
    </DataDisplay.badge>
    """
  end

  defp color(variant) when variant in [:success, :warning, :error, :info], do: variant
  defp color(_variant), do: :neutral
end
