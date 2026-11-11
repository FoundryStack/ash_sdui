defmodule SduiDemo.Budgeting.Indicator do
  @moduledoc false
  use Ash.Resource, domain: SduiDemo.Budgeting, data_layer: Ash.DataLayer.Ets

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tree_id, :string, allow_nil?: false, public?: true)
    attribute(:code, :string, allow_nil?: false, public?: true)
    attribute(:name, :string, allow_nil?: false, public?: true)
    attribute(:parent_id, :uuid, public?: true)

    attribute(:kind, :atom,
      allow_nil?: false,
      public?: true,
      constraints: [one_of: [:group, :income, :expense, :formula]]
    )

    attribute(:account, :string, public?: true)
    attribute(:formula, :string, public?: true)
    attribute(:position, :integer, default: 0, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: :*])
  end
end
