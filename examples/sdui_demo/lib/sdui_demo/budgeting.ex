defmodule SduiDemo.Budgeting do
  @moduledoc "Demo budgets with an indicator tree, after RESHER budgeting FR-016/017/028/029."
  use Ash.Domain

  resources do
    resource(SduiDemo.Budgeting.Budget)
    resource(SduiDemo.Budgeting.Indicator)
    resource(SduiDemo.Budgeting.BudgetLine)
    resource(SduiDemo.Budgeting.IndicatorLink)
  end
end
