defmodule SduiDemo.UI.Resources.BudgetUI do
  @moduledoc "Budget indicators tab, advanced mode (RESHER budgets FR-016/017/029)."
  use AshSDUI.Resource.Standalone

  alias SduiDemo.Budgeting.Budget

  sdui do
    for_resource(Budget)

    view(:show,
      recipe: :grid,
      read_action: :read,
      layout: :sdui,
      title: "Budget indicators",
      grid: [
        id: "indicators",
        source: [action: {Budget, :indicator_view}, args: [budget_id: {:subject, :id}]],
        row_header: "Indicator",
        row_totals: [label: "Year"],
        edit: [
          action: {Budget, :set_indicator_cell},
          args: [
            budget_id: {:subject, :id},
            indicator_id: :row_id,
            period: {:column, :date},
            value: :value
          ]
        ],
        commands: [
          recalc: [
            label: "Recalculate by links",
            action: {Budget, :apply_indicator_links},
            args: [budget_id: {:subject, :id}]
          ]
        ]
      ]
    )

    ui_binding(:record, source: {:resource, Budget}, many?: false)
  end
end
