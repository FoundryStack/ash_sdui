# FR-DS-56: a bill whose lines pick a part; retired parts are not offered.

defmodule AshSDUI.TestFixtures.BillDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.BillPart)
    resource(AshSDUI.TestFixtures.BillLine)
    resource(AshSDUI.TestFixtures.Bill)
  end
end

defmodule AshSDUI.TestFixtures.BillPart do
  @moduledoc false
  use Ash.Resource, domain: AshSDUI.TestFixtures.BillDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, public?: true)
    attribute(:retired, :boolean, default: false, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:name, :retired], update: [:name, :retired]])
  end
end

defmodule AshSDUI.TestFixtures.BillLine do
  @moduledoc false
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.BillDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  sdui do
    ui_field(:part_id,
      label: "Part",
      order: 1,
      option_label: :name,
      option_filter: [retired: false],
      option_sort: [name: :asc]
    )

    ui_field(:note, label: "Note", order: 2)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:bill_id, :uuid, public?: true)
    attribute(:note, :string, public?: true)
  end

  relationships do
    belongs_to(:part, AshSDUI.TestFixtures.BillPart, public?: true, attribute_public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:part_id, :note], update: [:part_id, :note]])
  end
end

defmodule AshSDUI.TestFixtures.Bill do
  @moduledoc false
  use Ash.Resource, domain: AshSDUI.TestFixtures.BillDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true)
  end

  relationships do
    has_many(:lines, AshSDUI.TestFixtures.BillLine,
      destination_attribute: :bill_id,
      sort: [note: :asc],
      public?: true
    )
  end

  actions do
    defaults([:read, :destroy, create: [:title]])

    update :update do
      primary?(true)
      require_atomic?(false)
      accept([:title])
      argument(:lines, {:array, :map})
      change(manage_relationship(:lines, type: :direct_control))
    end
  end
end

defmodule AshSDUI.TestFixtures.BillCardsUI do
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.Bill)
    view(:edit, recipe: :form, action: :update)
    ui_field(:title, label: "Title", order: 1)
    ui_nested_form(:lines, label: "Lines", style: :list)
  end
end

defmodule AshSDUI.TestFixtures.BillCardsLive do
  use AshSDUI.LiveResource,
    ui: AshSDUI.TestFixtures.BillCardsUI,
    view: :edit,
    form_name: "bill",
    domain: AshSDUI.TestFixtures.BillDomain
end

defmodule AshSDUI.TestFixtures.BillTableUI do
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.Bill)
    view(:edit, recipe: :form, action: :update)
    ui_field(:title, label: "Title", order: 1)
    ui_nested_form(:lines, label: "Lines", style: :line_items)
  end
end

defmodule AshSDUI.TestFixtures.BillTableLive do
  use AshSDUI.LiveResource,
    ui: AshSDUI.TestFixtures.BillTableUI,
    view: :edit,
    form_name: "bill",
    domain: AshSDUI.TestFixtures.BillDomain
end
