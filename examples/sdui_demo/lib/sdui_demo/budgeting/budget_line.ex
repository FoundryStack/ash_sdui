defmodule SduiDemo.Budgeting.BudgetLine do
  @moduledoc false
  use Ash.Resource, domain: SduiDemo.Budgeting, data_layer: Ash.DataLayer.Ets

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:budget_id, :uuid, allow_nil?: false, public?: true)

    attribute(:section, :atom,
      allow_nil?: false,
      public?: true,
      constraints: [one_of: [:income, :expense]]
    )

    attribute(:account, :string, allow_nil?: false, public?: true)
    attribute(:department, :string, default: "Main", public?: true)
    attribute(:date, :date, allow_nil?: false, public?: true)
    attribute(:amount, :decimal, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: :*, update: [:amount]])
  end
end
