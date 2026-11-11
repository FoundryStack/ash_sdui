defmodule SduiDemo.UI.Grids.BudgetIndicators do
  @moduledoc "Budget indicators tab, advanced mode (RESHER budgets FR-016/017/029)."
  alias SduiDemo.Budgeting.Budget

  use AshSDUI.Grid,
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
end
