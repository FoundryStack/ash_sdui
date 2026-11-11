defmodule SduiDemo.Sales.Item do
  use Ash.Resource,
    domain: SduiDemo.Sales,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:sku, :string, allow_nil?: false, public?: true)
    attribute(:name, :string, allow_nil?: false, public?: true)
    attribute(:list_price, :decimal, allow_nil?: false, public?: true)
    attribute(:stock, :integer, default: 0, public?: true)
  end

  calculations do
    calculate(
      :picker_label,
      :string,
      expr(
        sku <>
          " " <> name <> " · " <> type(list_price, :string) <> " · stock " <> type(stock, :string)
      )
    )
  end

  actions do
    defaults([:read, :destroy, create: [:sku, :name, :list_price, :stock]])
  end
end
