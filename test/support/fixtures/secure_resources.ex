defmodule AshSDUI.TestFixtures.Secure.Actor do
  @moduledoc false
  defstruct [:id, :company_id, role: :member]
end

defmodule AshSDUI.TestFixtures.Secure.Note do
  @moduledoc false
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.Secure.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private?(false)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:company_id)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false, public?: true)
    attribute(:secret, :string, public?: true)
    attribute(:archived, :boolean, allow_nil?: false, default: false, public?: true)
    attribute(:company_id, :string, allow_nil?: false, public?: true)
  end

  relationships do
    has_many :comments, AshSDUI.TestFixtures.Secure.Comment do
      destination_attribute(:note_id)
      public?(true)
    end
  end

  calculations do
    calculate(:title_length, :integer, expr(string_length(title)), public?: true)
  end

  aggregates do
    count(:comment_count, :comments, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:title, :secret, :archived], update: [:title, :secret]])

    read :active do
      filter(expr(archived == false))
    end

    update :archive do
      accept([])
      change(set_attribute(:archived, true))
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(actor_present())
    end

    policy action_type([:create, :update, :destroy]) do
      authorize_if(actor_attribute_equals(:role, :admin))
    end

    policy action(:archive) do
      forbid_if(expr(title == "Locked"))
      authorize_if(always())
    end
  end

  field_policies do
    field_policy :secret do
      authorize_if(actor_attribute_equals(:role, :admin))
    end

    field_policy :* do
      authorize_if(always())
    end
  end
end

defmodule AshSDUI.TestFixtures.Secure.Comment do
  @moduledoc false
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.Secure.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private?(false)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:company_id)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:body, :string, public?: true)
    attribute(:company_id, :string, allow_nil?: false, public?: true)
  end

  relationships do
    belongs_to :note, AshSDUI.TestFixtures.Secure.Note do
      public?(true)
      attribute_writable?(true)
    end
  end

  actions do
    defaults([:read, create: [:body, :note_id]])
  end

  policies do
    policy always() do
      authorize_if(actor_present())
    end
  end
end

defmodule AshSDUI.TestFixtures.Secure.LayoutNode do
  @moduledoc false
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.Secure.Domain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private?(false)
  end

  multitenancy do
    strategy(:attribute)
    attribute(:company_id)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:component_name, :string, allow_nil?: false, public?: true)
    attribute(:static_props, :map, default: %{}, public?: true)
    attribute(:subject_resource, :string, public?: true)
    attribute(:subject_id, :string, public?: true)
    attribute(:region, :atom, default: :default, public?: true)
    attribute(:order, :integer, default: 0, public?: true)
    attribute(:status, :atom, allow_nil?: false, default: :draft, public?: true)
    attribute(:name, :string, public?: true)
    attribute(:parent_id, :uuid, public?: true)
    attribute(:company_id, :string, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      accept([
        :component_name,
        :static_props,
        :subject_resource,
        :subject_id,
        :region,
        :order,
        :status,
        :name,
        :parent_id
      ])
    end

    update :publish do
      change(set_attribute(:status, :published))
    end
  end

  policies do
    policy always() do
      authorize_if(actor_attribute_equals(:role, :admin))
    end
  end
end

defmodule AshSDUI.TestFixtures.Secure.Domain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.Secure.Note)
    resource(AshSDUI.TestFixtures.Secure.Comment)
    resource(AshSDUI.TestFixtures.Secure.LayoutNode)
  end
end

defmodule AshSDUI.TestFixtures.Secure.NoteUI do
  @moduledoc false
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.Secure.Note)
    view(:index, recipe: :collection, read_action: :active, title: "Notes")
    view(:show, recipe: :detail, read_action: :active)
    view(:new, recipe: :form, action: :create)

    ui_field(:title, label: "Title", order: 1)
    ui_field(:secret, label: "Secret", order: 2)
    ui_field(:title_length, label: "Length", order: 3)
    ui_field(:comment_count, label: "Comments", order: 4)
  end
end

defmodule AshSDUI.TestFixtures.Secure.NoteFeedUI do
  @moduledoc false
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.Secure.Note)
    view(:index, recipe: :collection, read_action: :active, title: "Note feed")

    ui_binding(:notes,
      source:
        {:pubsub, "notes:{tenant}",
         [source: {:resource, AshSDUI.TestFixtures.Secure.Note}, event: :note_changed]},
      many?: true,
      update: :merge
    )

    ui_field(:title, label: "Title", order: 1)
    ui_field(:secret, label: "Secret", order: 2)
  end
end
