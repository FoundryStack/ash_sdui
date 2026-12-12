defmodule SduiDemo.Sales do
  use Ash.Domain

  resources do
    resource(SduiDemo.Sales.Warehouse)
    resource(SduiDemo.Sales.Currency)
    resource(SduiDemo.Sales.Item)
    resource(SduiDemo.Sales.Order)
    resource(SduiDemo.Sales.OrderLine)
    resource(SduiDemo.Sales.PaymentPlanRow)
  end
end
