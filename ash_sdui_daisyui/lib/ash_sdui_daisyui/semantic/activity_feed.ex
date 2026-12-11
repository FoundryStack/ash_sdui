defmodule AshSDUIDaisyUI.Semantic.ActivityFeed do
  @moduledoc "`AshSDUI.ActivityFeed@v1` as a daisyUI `timeline`."

  use AshSDUIDaisyUI.Semantic, name: "AshSDUI.ActivityFeed@v1"

  alias AshSDUIDaisyUI.Components.DataDisplay

  def render(assigns) do
    assigns =
      defaults(assigns, items: nil, bound_value: nil, empty_title: "No activity yet", class: nil)

    items =
      Enum.map(assigns.items || List.wrap(assigns.bound_value), fn item ->
        %{
          title: Map.get(item, :title),
          body: Map.get(item, :body),
          start: Map.get(item, :meta)
        }
      end)

    assigns = assign(assigns, :items, items)

    ~H"""
    <section class={["rounded-box border border-base-300 bg-base-100 p-5", @class]} data-testid="activity-feed">
      <%= if @items == [] do %>
        <AshSDUIDaisyUI.Semantic.EmptyState.render title={@empty_title} />
      <% else %>
        <DataDisplay.timeline items={@items} style="compact" />
      <% end %>
    </section>
    """
  end
end
