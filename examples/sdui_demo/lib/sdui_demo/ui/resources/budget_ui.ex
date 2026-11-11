defmodule SduiDemo.UI.Resources.BudgetUI do
  @moduledoc false
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(SduiDemo.Budgeting.Budget)
    view(:show, recipe: :grid, read_action: :read, layout: :sdui, title: "Budget indicators")
    ui_binding(:record, source: {:resource, SduiDemo.Budgeting.Budget}, many?: false)
  end
end
