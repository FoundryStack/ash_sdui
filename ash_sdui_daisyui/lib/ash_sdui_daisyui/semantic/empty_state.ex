defmodule AshSDUIDaisyUI.Semantic.EmptyState do
  @moduledoc "`AshSDUI.EmptyState@v1` as a daisyUI `hero`."

  use AshSDUIDaisyUI.Semantic, name: "AshSDUI.EmptyState@v1"

  alias AshSDUIDaisyUI.Components.Layout

  def render(assigns) do
    assigns = defaults(assigns, title: "No records", body: nil, action: [], class: nil)

    ~H"""
    <Layout.hero
      title={@title}
      text={@body}
      actions={@action}
      class={["bg-base-100 border border-base-300", @class]}
      data-testid="empty-state"
    />
    """
  end
end
