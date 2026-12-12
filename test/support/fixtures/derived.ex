# Fixtures for derived screens (docs/explanation/derived_screens.md).
# None of these resources use the AshSDUI extension; their UI is derived.

defmodule AshSDUI.TestFixtures.Flaggable do
  @moduledoc false
  # A stand-in Spark extension so recipe matching is tested without optional packages.
  @flaggable %Spark.Dsl.Section{
    name: :flaggable,
    schema: [attribute: [type: :atom, default: :flagged]]
  }

  use Spark.Dsl.Extension, sections: [@flaggable]
end

defmodule AshSDUI.TestFixtures.DerivedDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.DerivedAuthor)
    resource(AshSDUI.TestFixtures.DerivedNote)
    resource(AshSDUI.TestFixtures.DerivedTopic)
    resource(AshSDUI.TestFixtures.DerivedFlagged)
    resource(AshSDUI.TestFixtures.DerivedGuarded)
  end
end

defmodule AshSDUI.TestFixtures.DerivedAuthor do
  @moduledoc false
  use Ash.Resource, domain: AshSDUI.TestFixtures.DerivedDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, allow_nil?: false, public?: true)
  end

  identities do
    identity(:unique_name, [:name], pre_check_with: AshSDUI.TestFixtures.DerivedDomain)
  end

  actions do
    defaults([:read, :destroy, create: [:name], update: [:name]])
  end
end

defmodule AshSDUI.TestFixtures.DerivedNote do
  @moduledoc false
  use Ash.Resource, domain: AshSDUI.TestFixtures.DerivedDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)

    attribute :title, :string do
      allow_nil?(false)
      public?(true)
      description("Headline")
    end

    attribute(:body, :string, public?: true)
    attribute(:pinned, :boolean, default: false, public?: true)
    attribute(:status, :atom, constraints: [one_of: [:draft, :published]], public?: true)
    attribute(:secret, :string, public?: true, sensitive?: true)
    attribute(:internal, :string)
  end

  relationships do
    belongs_to(:author, AshSDUI.TestFixtures.DerivedAuthor,
      public?: true,
      attribute_public?: true,
      attribute_writable?: true
    )
  end

  identities do
    identity(:unique_title, [:title], pre_check_with: AshSDUI.TestFixtures.DerivedDomain)
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)
      accept([:title, :body, :pinned, :status, :author_id])
    end

    update :update do
      primary?(true)
      require_atomic?(false)
      accept([:title, :body, :pinned, :status, :author_id])
    end

    update :pin do
      require_atomic?(false)
      change(set_attribute(:pinned, true))
    end

    update :rename do
      require_atomic?(false)
      argument(:new_title, :string, allow_nil?: false)
      change(set_attribute(:title, arg(:new_title)))
    end

    action :export, :string do
      run(fn _input, _context -> {:ok, "exported"} end)
    end
  end
end

defmodule AshSDUI.TestFixtures.DerivedTopic do
  @moduledoc false
  # Read-only: no create/update/destroy, so no forms and no write intents.
  use Ash.Resource, domain: AshSDUI.TestFixtures.DerivedDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:label, :string, public?: true)
  end

  actions do
    defaults([:read])
  end
end

defmodule AshSDUI.TestFixtures.DerivedFlagged do
  @moduledoc false
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.DerivedDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.TestFixtures.Flaggable]

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true)
    attribute(:flagged, :boolean, default: false, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:title, :flagged], update: [:title, :flagged]])
  end
end

defmodule AshSDUI.TestFixtures.DerivedGuarded do
  @moduledoc false
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.DerivedDomain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:title], update: [:title]])
  end

  policies do
    policy action_type(:read) do
      authorize_if(always())
    end

    policy action_type([:create, :update, :destroy]) do
      authorize_if(actor_present())
    end
  end
end

defmodule AshSDUI.TestFixtures.DerivedNoteUI do
  @moduledoc false
  # Declares only what differs from the derived declaration.
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.DerivedNote)

    ui_field(:body, widget: :textarea)
    ui_field(:pinned, hidden: true)
    ui_intent(:destroy, label: "Remove")
    ui_intent(:export, hidden: true)
  end
end

defmodule AshSDUI.TestFixtures.FlagRecipe do
  @moduledoc false
  use AshSDUI.Recipe, extensions: [AshSDUI.TestFixtures.Flaggable]

  alias AshSDUI.Declaration

  @impl true
  def contribute(declaration, _resource) do
    declaration
    |> Declaration.put_field(:flagged, badge?: true, label: "Flag")
    |> Declaration.put_intent(:toggle_flag,
      label: "Toggle flag",
      placement: :row,
      target: {:event, "toggle_flag"}
    )
    |> Declaration.put_view(:index, title: "Flagged items")
  end
end

defmodule AshSDUI.TestFixtures.ReadOnlyRecipe do
  @moduledoc false
  # Predicate recipe: every resource without a create action.
  use AshSDUI.Recipe

  @impl true
  def match?(resource), do: is_nil(Ash.Resource.Info.primary_action(resource, :create))

  @impl true
  def contribute(declaration, _resource),
    do: AshSDUI.Declaration.put_view(declaration, :index, title: "Catalog")
end
