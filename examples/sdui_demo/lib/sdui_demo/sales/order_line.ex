defmodule SduiDemo.Sales.OrderLine do
  use Ash.Resource,
    domain: SduiDemo.Sales,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  alias SduiDemo.Sales.OrderRules

  ets do
    private?(false)
  end

  sdui do
    ui_field(:item_id,
      label: "Item",
      widget: :select,
      option_label: :picker_label,
      prompt: "Pick an item",
      order: 1
    )

    ui_field(:warehouse_id,
      label: "Warehouse",
      widget: :select,
      prompt: "Warehouse",
      visible_when: {OrderRules, :line_warehouse_visible?},
      order: 2
    )

    ui_field(:quantity, label: "Qty", widget: :number, order: 3)

    ui_field(:price,
      label: "Price",
      widget: :number,
      editable_when: {OrderRules, :price_editable?},
      order: 4
    )

    ui_field(:discount, label: "Disc. %", widget: :number, order: 5)
    ui_field(:vat_rate, label: "VAT %", widget: :number, order: 6)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:order_id, :uuid, public?: true)
    attribute(:item_id, :uuid, public?: true)
    attribute(:warehouse_id, :uuid, public?: true)
    attribute(:quantity, :decimal, default: Decimal.new(1), public?: true)
    attribute(:price, :decimal, public?: true)
    attribute(:discount, :decimal, default: Decimal.new(0), public?: true)
    attribute(:vat_rate, :decimal, default: Decimal.new(22), public?: true)
  end

  relationships do
    belongs_to :item, SduiDemo.Sales.Item do
      source_attribute(:item_id)
      define_attribute?(false)
    end

    belongs_to :warehouse, SduiDemo.Sales.Warehouse do
      source_attribute(:warehouse_id)
      define_attribute?(false)
    end
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)
      accept([:item_id, :warehouse_id, :quantity, :price, :discount, :vat_rate])
      change(SduiDemo.Sales.PriceRight)
    end

    update :update do
      primary?(true)
      require_atomic?(false)
      accept([:item_id, :warehouse_id, :quantity, :price, :discount, :vat_rate])
      change(SduiDemo.Sales.PriceRight)
    end
  end
end
