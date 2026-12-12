defmodule SduiDemo.Sales.Currency do
  use Ash.Resource,
    domain: SduiDemo.Sales,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, allow_nil?: false, public?: true)
    attribute(:rate, :decimal, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:name, :rate]])
  end
end
