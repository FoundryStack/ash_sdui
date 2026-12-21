defmodule AshSDUI.TestFixtures.JournalDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.JournalEntry)
    resource(AshSDUI.TestFixtures.JournalLine)
  end
end

defmodule AshSDUI.TestFixtures.JournalEntry.Label do
  @moduledoc false
  # A calculation with no expression: the data layer cannot sort by it.
  use Ash.Resource.Calculation

  @impl true
  def calculate(records, _opts, _context), do: Enum.map(records, &"No. #{&1.number}")
end

defmodule AshSDUI.TestFixtures.JournalEntry do
  @moduledoc false
  # FR-DS-51 to FR-DS-54: a growing journal. Its read pages by key, it has an aggregate and two
  # calculations (one sortable, one not), and `mark` runs in bulk; a policy forbids `mark` on a
  # closed entry.
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.JournalDomain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshSDUI.Resource]

  sdui do
    ui_query(:default, default_sort: :number, totals: [amount: :sum])
  end

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:number, :integer, public?: true)
    attribute(:amount, :decimal, public?: true)
    attribute(:closed, :boolean, default: false, public?: true)
    attribute(:marked, :boolean, default: false, public?: true)
  end

  relationships do
    has_many :lines, AshSDUI.TestFixtures.JournalLine do
      destination_attribute(:entry_id)
      public?(true)
    end
  end

  calculations do
    calculate(:double_amount, :decimal, expr(amount * 2), public?: true)
    calculate(:label, :string, AshSDUI.TestFixtures.JournalEntry.Label, public?: true)
  end

  aggregates do
    count(:line_count, :lines, public?: true)
  end

  actions do
    defaults([:destroy, create: [:number, :amount, :closed]])

    read :read do
      primary?(true)
      pagination(keyset?: true, offset?: true, required?: false, default_limit: 50)
    end

    update :mark do
      accept([])
      change(set_attribute(:marked, true))
    end
  end

  policies do
    policy action(:mark) do
      forbid_if(expr(closed == true))
      authorize_if(always())
    end

    policy action_type([:read, :create, :destroy]) do
      authorize_if(always())
    end
  end
end

defmodule AshSDUI.TestFixtures.JournalLine do
  @moduledoc false
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.JournalDomain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
  end

  relationships do
    belongs_to(:entry, AshSDUI.TestFixtures.JournalEntry, public?: true)
  end

  actions do
    defaults([:read, create: [:entry_id]])
  end
end
