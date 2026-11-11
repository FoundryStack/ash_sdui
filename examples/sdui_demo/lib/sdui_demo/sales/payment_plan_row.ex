defmodule SduiDemo.Sales.PaymentPlanRow do
  use Ash.Resource,
    domain: SduiDemo.Sales,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  ets do
    private?(false)
  end

  sdui do
    ui_field(:due_date, label: "Due", widget: :date, order: 1)
    ui_field(:amount, label: "Amount", widget: :number, order: 2)
    ui_field(:kind, label: "Payment kind", widget: :select, order: 3)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:order_id, :uuid, public?: true)
    attribute(:due_date, :date, public?: true)
    attribute(:amount, :decimal, public?: true)

    attribute(:kind, :atom,
      constraints: [one_of: [:cash, :cashless]],
      default: :cashless,
      allow_nil?: false,
      public?: true
    )
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)
      accept([:due_date, :amount, :kind])
    end

    update :update do
      primary?(true)
      accept([:due_date, :amount, :kind])
    end
  end
end
