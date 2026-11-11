defmodule SduiDemo.UI.Resources.PaymentUI do
  @moduledoc false
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(SduiDemo.Treasury.Payment)

    view(:index,
      recipe: :grid,
      read_action: :read,
      layout: :sdui,
      title: "Payment calendar",
      grid: SduiDemo.UI.Grids.PaymentCalendar
    )
  end
end
