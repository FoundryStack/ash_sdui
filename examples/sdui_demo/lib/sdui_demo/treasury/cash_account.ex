defmodule SduiDemo.Treasury.CashAccount do
  @moduledoc false
  use Ash.Resource,
    domain: SduiDemo.Treasury,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id, writable?: true)
    attribute(:organization, :string, allow_nil?: false, public?: true)
    attribute(:name, :string, allow_nil?: false, public?: true)
    attribute(:currency, :string, allow_nil?: false, public?: true)
    attribute(:opening_balance, :decimal, default: 0, public?: true)
    attribute(:min_balance, :decimal, default: 0, public?: true)
    attribute(:position, :integer, default: 0, public?: true)
  end

  actions do
    defaults([:read, create: :*])
  end

  policies do
    policy action_type(:read) do
      authorize_if(actor_attribute_equals(:role, :finance))
      authorize_if(expr(id in ^actor(:account_ids)))
    end

    policy action_type(:create) do
      authorize_if(actor_attribute_equals(:role, :finance))
    end
  end
end
