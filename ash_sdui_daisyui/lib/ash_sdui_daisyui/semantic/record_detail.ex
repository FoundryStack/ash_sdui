defmodule AshSDUIDaisyUI.Semantic.RecordDetail do
  @moduledoc "`AshSDUI.RecordDetail@v1` as a daisyUI `card` of field rows."

  use AshSDUIDaisyUI.Semantic, name: "AshSDUI.RecordDetail@v1"

  alias AshSDUIDaisyUI.Components.DataDisplay

  def render(assigns) do
    assigns = defaults(assigns, subject: nil, fields: [], bindings: %{}, class: nil)

    ~H"""
    <DataDisplay.card style="border" class={@class} data-testid="record-detail">
      <dl class="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <div :for={field <- @fields}>
          <dt class="text-sm font-medium opacity-60">{field.label}</dt>
          <dd class="mt-1">
            <AshSDUI.Components.FieldValue.render subject={@subject} field={field} bindings={@bindings} />
          </dd>
        </div>
      </dl>
    </DataDisplay.card>
    """
  end
end
