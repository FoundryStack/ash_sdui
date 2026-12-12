# Fixtures for the shell, layers, navigation, and flows
# (docs/explanation/derived_screens.md, FR-DS-14..FR-DS-28).
# No resource here has a UI module; every screen is derived.

defmodule AshSDUI.TestFixtures.StateMachine do
  @moduledoc false
  # A stand-in with the same DSL shape as AshStateMachine's `state_machine`
  # section, so the state machine recipe is tested without the optional package.

  defmodule Transition do
    @moduledoc false
    defstruct [:action, :from, :to, :__identifier__, :__spark_metadata__]
  end

  @transition %Spark.Dsl.Entity{
    name: :transition,
    target: Transition,
    args: [:action],
    schema: [
      action: [type: :atom, required: true],
      from: [type: {:wrap_list, :atom}, required: true],
      to: [type: {:wrap_list, :atom}, required: true]
    ]
  }

  @transitions %Spark.Dsl.Section{name: :transitions, entities: [@transition]}

  @state_machine %Spark.Dsl.Section{
    name: :state_machine,
    schema: [
      state_attribute: [type: :atom, default: :state],
      initial_states: [type: {:list, :atom}, default: []]
    ],
    sections: [@transitions]
  }

  use Spark.Dsl.Extension, sections: [@state_machine]
end

defmodule AshSDUI.TestFixtures.ShopDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.ShopCustomer)
    resource(AshSDUI.TestFixtures.ShopOrder)
    resource(AshSDUI.TestFixtures.ShopLine)
    resource(AshSDUI.TestFixtures.ShopProduct)
    resource(AshSDUI.TestFixtures.ShopPayment)
    resource(AshSDUI.TestFixtures.ShopInvoice)
    resource(AshSDUI.TestFixtures.ShopShipment)
    resource(AshSDUI.TestFixtures.ShopVault)
  end
end

defmodule AshSDUI.TestFixtures.ShopCustomer do
  @moduledoc false
  use Ash.Resource, domain: AshSDUI.TestFixtures.ShopDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, public?: true)
  end

  relationships do
    has_many(:orders, AshSDUI.TestFixtures.ShopOrder,
      public?: true,
      destination_attribute: :customer_id
    )
  end

  actions do
    defaults([:read, :destroy, create: [:name], update: [:name]])
  end
end

defmodule AshSDUI.TestFixtures.ShopOrder do
  @moduledoc false
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.ShopDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.TestFixtures.StateMachine]

  attributes do
    uuid_primary_key(:id)
    attribute(:number, :string, public?: true)

    attribute(:state, :atom,
      constraints: [one_of: [:pending, :paid, :shipped]],
      default: :pending,
      public?: true
    )
  end

  relationships do
    belongs_to(:customer, AshSDUI.TestFixtures.ShopCustomer,
      public?: true,
      attribute_public?: true,
      attribute_writable?: true
    )

    has_many(:lines, AshSDUI.TestFixtures.ShopLine,
      public?: true,
      destination_attribute: :order_id
    )

    has_many(:payments, AshSDUI.TestFixtures.ShopPayment,
      public?: true,
      destination_attribute: :order_id
    )

    has_one(:invoice, AshSDUI.TestFixtures.ShopInvoice,
      public?: true,
      destination_attribute: :order_id
    )
  end

  state_machine do
    state_attribute(:state)
    initial_states([:pending])

    transitions do
      transition(:pay, from: :pending, to: :paid)
      transition(:ship, from: :paid, to: :shipped)
    end
  end

  actions do
    defaults([:read, :destroy, create: [:number, :customer_id], update: [:number]])

    update :pay do
      require_atomic?(false)
      change(set_attribute(:state, :paid))
    end

    update :ship do
      require_atomic?(false)
      change(set_attribute(:state, :shipped))
    end
  end
end

defmodule AshSDUI.TestFixtures.ShopLine do
  @moduledoc false
  use Ash.Resource, domain: AshSDUI.TestFixtures.ShopDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:quantity, :integer, public?: true)
  end

  relationships do
    belongs_to(:order, AshSDUI.TestFixtures.ShopOrder,
      public?: true,
      attribute_public?: true,
      attribute_writable?: true
    )

    belongs_to(:product, AshSDUI.TestFixtures.ShopProduct,
      public?: true,
      attribute_public?: true,
      attribute_writable?: true
    )
  end

  actions do
    defaults([
      :read,
      :destroy,
      create: [:quantity, :order_id, :product_id],
      update: [:quantity, :product_id]
    ])
  end
end

defmodule AshSDUI.TestFixtures.ShopProduct do
  @moduledoc false
  use Ash.Resource, domain: AshSDUI.TestFixtures.ShopDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:name], update: [:name]])
  end
end

defmodule AshSDUI.TestFixtures.ShopPayment do
  @moduledoc false
  use Ash.Resource, domain: AshSDUI.TestFixtures.ShopDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:amount, :integer, public?: true)
  end

  relationships do
    belongs_to(:order, AshSDUI.TestFixtures.ShopOrder,
      public?: true,
      attribute_public?: true,
      attribute_writable?: true
    )
  end

  actions do
    defaults([:read, create: [:amount, :order_id]])
  end
end

defmodule AshSDUI.TestFixtures.ShopInvoice do
  @moduledoc false
  use Ash.Resource, domain: AshSDUI.TestFixtures.ShopDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:number, :string, public?: true)
  end

  relationships do
    belongs_to(:order, AshSDUI.TestFixtures.ShopOrder,
      public?: true,
      attribute_public?: true,
      attribute_writable?: true
    )
  end

  actions do
    defaults([:read, create: [:number, :order_id]])
  end
end

defmodule AshSDUI.TestFixtures.ShopShipment do
  @moduledoc false
  # Based on an order, but the order has no relationship back to it.
  use Ash.Resource, domain: AshSDUI.TestFixtures.ShopDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:carrier, :string, public?: true)
  end

  relationships do
    belongs_to(:order, AshSDUI.TestFixtures.ShopOrder,
      public?: true,
      attribute_public?: true,
      attribute_writable?: true
    )
  end

  actions do
    defaults([:read, create: [:carrier, :order_id]])
  end
end

defmodule AshSDUI.TestFixtures.ShopVault do
  @moduledoc false
  # Readable only with an actor: the derived menu hides it from anonymous users.
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.ShopDomain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  attributes do
    uuid_primary_key(:id)
    attribute(:label, :string, public?: true)
  end

  actions do
    defaults([:read])
  end

  policies do
    policy action_type(:read) do
      authorize_if(actor_present())
    end
  end
end

defmodule AshSDUI.TestFixtures.CheckoutFlow do
  @moduledoc false
  use AshSDUI.Flow,
    name: :checkout,
    title: "Checkout",
    steps: [
      order: [resource: AshSDUI.TestFixtures.ShopOrder, mode: :new],
      payment: [
        resource: AshSDUI.TestFixtures.ShopPayment,
        mode: :new,
        carry: [order_id: {:step, :order, :id}]
      ]
    ]
end

defmodule AshSDUI.TestFixtures.ShopDashboard do
  @moduledoc false
  use Phoenix.Component

  def render(assigns) do
    ~H"""
    <section class="dashboard">Dashboard</section>
    """
  end
end

defmodule AshSDUI.TestFixtures.ShopRouter do
  @moduledoc false
  use Phoenix.Router
  import Phoenix.LiveView.Router
  import AshSDUI.Routes

  scope "/shop" do
    ash_sdui_routes(AshSDUI.TestFixtures.ShopDomain,
      flows: [AshSDUI.TestFixtures.CheckoutFlow],
      components: [{:dashboard, {AshSDUI.TestFixtures.ShopDashboard, :render}}],
      presentation: :miller,
      presentations: %{AshSDUI.TestFixtures.ShopCustomer => :drawer}
    )
  end
end

defmodule AshSDUI.TestFixtures.ShopPaths do
  @moduledoc false
  use AshSDUI.Paths, router: AshSDUI.TestFixtures.ShopRouter
end
