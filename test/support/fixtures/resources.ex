defmodule AshSDUI.TestFixtures.FormResource do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  attributes do
    uuid_primary_key(:id)

    attribute :title, :string do
      allow_nil?(false)
    end

    attribute :body, :string do
      allow_nil?(false)
    end

    attribute(:email, :string)
    attribute(:internal_note, :string)
  end

  actions do
    create :create do
      accept([:title, :body, :email, :internal_note])
    end
  end

  sdui do
    default_component("Form.Card@v1")
    ui_field(:title, label: "Title", order: 1)
    ui_field(:body, label: "Body", order: 2, widget: :textarea)
    ui_field(:email, label: "Email", order: 3, widget: :email)
    ui_field(:internal_note, label: "Internal", order: 4, hidden: true)
  end
end

defmodule AshSDUI.TestFixtures.ComponentFormResource do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  attributes do
    uuid_primary_key(:id)
    attribute(:body, :string)
  end

  actions do
    create :create do
      accept([:body])
    end
  end

  sdui do
    default_component("Component.Form@v1")
    ui_field(:body, field_component: ExampleFieldComponent)
  end
end

defmodule AshSDUI.TestFixtures.MockPlayerResource do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    action(:noop, :boolean, run: fn _input, _context -> {:ok, true} end)
  end

  sdui do
    default_component("Player.Card@v1")
  end
end

defmodule AshSDUI.TestFixtures.MockResourceWithoutComponent do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    action(:noop, :boolean, run: fn _input, _context -> {:ok, true} end)
  end

  sdui do
  end
end

defmodule AshSDUI.TestFixtures.ScreenArticle do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  attributes do
    uuid_primary_key(:id)

    attribute :title, :string do
      allow_nil?(false)
    end

    attribute :body, :string do
      allow_nil?(false)
    end

    attribute(:internal_notes, :string)
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      accept([:title, :body, :internal_notes])
    end

    update :update do
      accept([:title, :body])
    end
  end

  sdui do
    default_component("Article.Card@v1")

    ui_intent(:create, style: :primary, label: "New Article", target: {:ash_action, :create})
    ui_intent(:update, style: :secondary, label: "Edit", target: {:ash_action, :update})
    ui_intent(:destroy, style: :destructive, label: "Delete", target: {:ash_action, :destroy})

    ui_field(:title, label: "Title", order: 1)
    ui_field(:body, label: "Body", order: 2, widget: :textarea)
    ui_field(:internal_notes, label: "Internal", order: 3)
  end
end

defmodule AshSDUI.TestFixtures.ScreenArticleUI do
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.ScreenArticle)
    default_component("Article.Card@v1")

    view(:index, recipe: :collection, read_action: :read, title: "Articles")
    view(:show, recipe: :detail, read_action: :read)
    view(:new, recipe: :form, action: :create)

    ui_intent(:create,
      style: :primary,
      label: "New Article",
      target: {:navigate, "/articles/new"},
      placement: :toolbar
    )

    ui_intent(:update,
      style: :secondary,
      label: "Edit",
      target: {:navigate, "/articles/:id/edit"},
      placement: :row,
      requires_actor?: true
    )

    ui_field(:title, label: "Title", order: 1, index?: true, show?: true, form?: true)

    ui_field(:body,
      label: "Body",
      order: 2,
      widget: :textarea,
      index?: false,
      show?: true,
      form?: true
    )

    ui_field(:internal_notes,
      label: "Internal",
      order: 3,
      index?: false,
      show?: true,
      form?: false,
      format: :badge,
      badge?: true
    )
  end
end

defmodule AshSDUI.TestFixtures.LiveResourcePost do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.LiveResourceBlog,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false)
  end

  actions do
    defaults([:read])

    create :create do
      accept([:title])
    end
  end
end

defmodule AshSDUI.TestFixtures.LiveResourceBlog do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.LiveResourcePost)
  end
end

defmodule AshSDUI.TestFixtures.LiveResourcePostUI do
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.LiveResourcePost)
    view(:index, recipe: :collection, read_action: :read, title: "Posts")
    ui_intent(:create, style: :primary, label: "New Post", target: {:navigate, "/posts/new"})
    ui_field(:title, label: "Title", index?: true)
  end
end

defmodule AshSDUI.TestFixtures.LiveCollectionPostUI do
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.LiveResourcePost)
    view(:index, recipe: :collection, read_action: :read, layout: :sdui, title: "Live Feed")

    ui_binding(:collection,
      source:
        {:pubsub, "ash_sdui:test_feed",
         [source: {:assign, :seed_feed}, event: :feed_update, reducer: :stream_event, key: :id]},
      many?: true,
      default: [],
      refresh: :subscription,
      update: :append
    )
  end
end

defmodule AshSDUI.TestFixtures.TestLayoutResource do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    action(:noop, :boolean, run: fn _input, _context -> {:ok, true} end)
  end

  sdui do
    default_component("Test.Card@v1")
  end
end

defmodule AshSDUI.TestFixtures.SDUIRootTenantPost do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.SDUIRootPolicyDomain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false)
    attribute(:account_id, :string, allow_nil?: false, public?: true)
  end

  actions do
    read :read do
      primary?(true)
    end

    create :create do
      primary?(true)
      accept([:title, :account_id])
    end
  end

  multitenancy do
    strategy(:attribute)
    attribute(:account_id)
  end
end

defmodule AshSDUI.TestFixtures.SDUIRootPolicyDomain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.SDUIRootTenantPost)
  end
end

defmodule AshSDUI.TestFixtures.CustomNodeResource do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.CustomNodeDomain,
    data_layer: Ash.DataLayer.Ets

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:component_name, :string, allow_nil?: false)
    attribute(:static_props, :map, default: %{})
    attribute(:subject_resource, :string)
    attribute(:subject_id, :string)
    attribute(:region, :atom, default: :default)
    attribute(:order, :integer, default: 0)
    attribute(:status, :atom, allow_nil?: false, default: :draft)
    attribute(:name, :string)
  end

  relationships do
    belongs_to(:parent, __MODULE__)
    has_many(:children, __MODULE__, destination_attribute: :parent_id)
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

    update :update do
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
end

defmodule AshSDUI.TestFixtures.CustomNodeDomain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.CustomNodeResource)
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.Basic do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    action(:noop, :boolean, run: fn _input, _context -> {:ok, true} end)
  end

  sdui do
    default_component("Card@v1")
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.WithDefault do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    action(:noop, :boolean, run: fn _input, _context -> {:ok, true} end)
  end

  sdui do
    default_component("Player.Profile@v2")
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.NoDefault do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    action(:noop, :boolean, run: fn _input, _context -> {:ok, true} end)
  end

  sdui do
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.WithActions do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  attributes do
    attribute(:id, :uuid,
      primary_key?: true,
      default: &Ecto.UUID.generate/0,
      allow_nil?: false
    )
  end

  actions do
    action(:create)
    action(:update)
    action(:delete)
  end

  sdui do
    ui_intent(:create, style: :primary, label: "New Player", icon: "plus")
    ui_intent(:update, style: :secondary)
    ui_intent(:delete, style: :destructive, icon: "trash")
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.ActionDefaults do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  attributes do
    attribute(:id, :uuid,
      primary_key?: true,
      default: &Ecto.UUID.generate/0,
      allow_nil?: false
    )
  end

  actions do
    action(:view)
  end

  sdui do
    ui_intent(:view)
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.ActionAttrs do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  attributes do
    attribute(:id, :uuid,
      primary_key?: true,
      default: &Ecto.UUID.generate/0,
      allow_nil?: false
    )
  end

  actions do
    action(:submit)
  end

  sdui do
    ui_intent(:submit, label: "Send Form", icon: "send")
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.WithAttrs do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    # The ui_fields name these arguments (VerifyFieldNames).
    action :noop, :boolean do
      argument(:name, :string)
      argument(:email, :string)
      argument(:created_at, :utc_datetime)
      run(fn _input, _context -> {:ok, true} end)
    end
  end

  sdui do
    ui_field(:name, label: "Player Name", order: 1)
    ui_field(:email, label: "Email Address", order: 2, hidden: true)
    ui_field(:created_at)
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.AttrDefaults do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    # The ui_fields name these arguments (VerifyFieldNames).
    action :noop, :boolean do
      argument(:status, :string)
      run(fn _input, _context -> {:ok, true} end)
    end
  end

  sdui do
    ui_field(:status)
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.AttrWidget do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    # The ui_fields name these arguments (VerifyFieldNames).
    action :noop, :boolean do
      argument(:body, :string)
      run(fn _input, _context -> {:ok, true} end)
    end
  end

  sdui do
    ui_field(:body, widget: :textarea)
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.LabelKey do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  attributes do
    attribute(:id, :uuid,
      primary_key?: true,
      default: &Ecto.UUID.generate/0,
      allow_nil?: false
    )
  end

  actions do
    action(:create)
  end

  sdui do
    ui_intent(:create, label_key: "player.action.create", icon: "plus")
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.AttrLabelKey do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    # The ui_fields name these arguments (VerifyFieldNames).
    action :noop, :boolean do
      argument(:name, :string)
      argument(:score, :integer)
      run(fn _input, _context -> {:ok, true} end)
    end
  end

  sdui do
    ui_field(:name, label_key: "player.name")
    ui_field(:score, label: "High Score")
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.GettextResource do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    action(:noop, :boolean, run: fn _input, _context -> {:ok, true} end)
  end

  sdui do
    gettext_backend(SduiDemo.Gettext)
    gettext_domain("myapp")
  end
end

defmodule AshSDUI.TestFixtures.ResourceExtension.DefaultDomainResource do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  actions do
    action(:noop, :boolean, run: fn _input, _context -> {:ok, true} end)
  end

  sdui do
  end
end

defmodule AshSDUI.TestFixtures.ViewArticleUI do
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.ScreenArticle)
    default_component("Article.Card@v1")

    view(:index,
      recipe: :collection,
      read_action: :read,
      title: "Knowledge Base",
      query: :default
    )

    view(:show, recipe: :detail, read_action: :read)
    view(:new, recipe: :form, action: :create)

    ui_query(:default,
      search: [:title],
      sort: [:title],
      filters: [:title],
      default_sort: [title: :asc],
      default_limit: 25
    )

    ui_binding(:collection,
      source: {:resource, AshSDUI.TestFixtures.ScreenArticle},
      many?: true,
      query: :default
    )

    ui_binding(:record,
      source: {:resource, AshSDUI.TestFixtures.ScreenArticle},
      many?: false
    )

    ui_intent(:create,
      style: :primary,
      label: "New Article",
      target: {:navigate, "/articles/new"},
      placement: :toolbar
    )

    ui_intent(:update,
      style: :secondary,
      label: "Edit",
      target: {:ash_action, :update},
      placement: :row,
      requires_actor?: true
    )

    ui_field(:title,
      label: "Title",
      order: 1,
      index?: true,
      show?: true,
      form?: true,
      filter?: true,
      sortable?: true,
      binding: :collection
    )

    ui_field(:body,
      label: "Body",
      order: 2,
      widget: :textarea,
      index?: false,
      show?: true,
      form?: true,
      binding: :record
    )
  end
end

defmodule AshSDUI.TestFixtures.RelationshipSelectDomain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.RelationshipAuthor)
    resource(AshSDUI.TestFixtures.RelationshipCover)
    resource(AshSDUI.TestFixtures.RelationshipComment)
    resource(AshSDUI.TestFixtures.RelationshipTag)
    resource(AshSDUI.TestFixtures.RelationshipArticleTag)
    resource(AshSDUI.TestFixtures.RelationshipArticle)
  end
end

defmodule AshSDUI.TestFixtures.RelationshipAuthor do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.RelationshipSelectDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:username, :string, allow_nil?: false)
    attribute(:email, :string)
  end

  actions do
    defaults([:read, :destroy])

    read :counted do
      prepare(fn query, _context ->
        send(self(), {:options_read, query.resource})
        query
      end)
    end

    create :create do
      primary?(true)
      accept([:username, :email])
    end

    update :update do
      primary?(true)
      accept([:username, :email])
    end
  end

  sdui do
    ui_field(:username, label: "Username", order: 1)
    ui_field(:email, label: "Email", order: 2, widget: :email)
  end
end

defmodule AshSDUI.TestFixtures.RelationshipCover do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.RelationshipSelectDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, allow_nil?: false)
    attribute(:article_id, :uuid)
  end

  relationships do
    belongs_to :article, AshSDUI.TestFixtures.RelationshipArticle do
      source_attribute(:article_id)
      define_attribute?(false)
    end
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)
      accept([:title, :article_id])
    end

    update :update do
      primary?(true)
      accept([:title, :article_id])
    end
  end

  sdui do
    ui_field(:title, label: "Title", order: 1)
  end
end

defmodule AshSDUI.TestFixtures.RelationshipComment do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.RelationshipSelectDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:body, :string, allow_nil?: false)
    attribute(:article_id, :uuid)
  end

  relationships do
    belongs_to :article, AshSDUI.TestFixtures.RelationshipArticle do
      source_attribute(:article_id)
      define_attribute?(false)
    end
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)
      accept([:body, :article_id])
    end

    update :update do
      primary?(true)
      accept([:body, :article_id])
    end
  end

  sdui do
    ui_field(:body, label: "Body", order: 1, widget: :textarea)
  end
end

defmodule AshSDUI.TestFixtures.RelationshipTag do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.RelationshipSelectDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, allow_nil?: false)
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)
      accept([:name])
    end

    update :update do
      primary?(true)
      accept([:name])
    end
  end

  sdui do
    ui_field(:name, label: "Name", order: 1)
  end
end

defmodule AshSDUI.TestFixtures.RelationshipArticleTag do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.RelationshipSelectDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:position, :integer)
  end

  relationships do
    belongs_to :article, AshSDUI.TestFixtures.RelationshipArticle do
      primary_key?(true)
      allow_nil?(false)
    end

    belongs_to :tag, AshSDUI.TestFixtures.RelationshipTag do
      primary_key?(true)
      allow_nil?(false)
    end
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)
      accept([:position])
    end

    update :update do
      primary?(true)
      accept([:position])
    end
  end

  sdui do
    ui_field(:position, label: "Position", order: 1)
  end
end

defmodule AshSDUI.TestFixtures.RelationshipArticle do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.RelationshipSelectDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)

    attribute :title, :string do
      allow_nil?(false)
    end

    attribute(:author_id, :uuid)
  end

  relationships do
    belongs_to :author, AshSDUI.TestFixtures.RelationshipAuthor do
      source_attribute(:author_id)
      define_attribute?(false)
    end

    has_one :cover, AshSDUI.TestFixtures.RelationshipCover do
      destination_attribute(:article_id)
    end

    has_many :comments, AshSDUI.TestFixtures.RelationshipComment do
      destination_attribute(:article_id)
    end

    many_to_many :tags, AshSDUI.TestFixtures.RelationshipTag do
      through(AshSDUI.TestFixtures.RelationshipArticleTag)
      source_attribute_on_join_resource(:article_id)
      destination_attribute_on_join_resource(:tag_id)
    end
  end

  actions do
    read :read do
      primary?(true)
    end

    create :create do
      primary?(true)
      accept([:title, :author_id])
      argument(:cover_id, :uuid)
      argument(:comment_ids, {:array, :uuid}, allow_nil?: true)
      argument(:tag_ids, {:array, :uuid}, allow_nil?: true)
      change(manage_relationship(:cover_id, :cover, type: :append_and_remove))
      change(manage_relationship(:comment_ids, :comments, type: :append_and_remove))
      change(manage_relationship(:tag_ids, :tags, type: :append_and_remove))
    end

    create :create_nested do
      primary?(false)
      accept([:title, :author_id])
      argument(:cover, :map)
      argument(:comments, {:array, :map}, allow_nil?: true)
      argument(:tags, {:array, :map}, allow_nil?: true)
      change(manage_relationship(:cover, :cover, type: :direct_control))
      change(manage_relationship(:comments, :comments, type: :direct_control))
      change(manage_relationship(:tags, :tags, type: :direct_control))
    end

    update :update do
      primary?(true)
      require_atomic?(false)
      accept([:title, :author_id])
      argument(:cover_id, :uuid)
      argument(:comment_ids, {:array, :uuid}, allow_nil?: true)
      argument(:tag_ids, {:array, :uuid}, allow_nil?: true)
      change(manage_relationship(:cover_id, :cover, type: :append_and_remove))
      change(manage_relationship(:comment_ids, :comments, type: :append_and_remove))
      change(manage_relationship(:tag_ids, :tags, type: :append_and_remove))
    end

    update :update_nested do
      primary?(false)
      require_atomic?(false)
      accept([:title, :author_id])
      argument(:cover, :map)
      argument(:comments, {:array, :map}, allow_nil?: true)
      argument(:tags, {:array, :map}, allow_nil?: true)
      change(manage_relationship(:cover, :cover, type: :direct_control))
      change(manage_relationship(:comments, :comments, type: :direct_control))
      change(manage_relationship(:tags, :tags, type: :direct_control))
    end
  end

  sdui do
    ui_field(:title, label: "Title", order: 1)
    ui_field(:author_id, label: "Author", order: 2)
  end
end

defmodule AshSDUI.TestFixtures.RelationshipArticleUI do
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.RelationshipArticle)

    view(:new, recipe: :form, action: :create)
    view(:edit, recipe: :form, action: :update)

    ui_field(:title, label: "Title", order: 1)
    ui_field(:author_id, label: "Author", order: 2)
    ui_field(:cover_id, label: "Cover", order: 3, relationship: :cover, option_label: :title)

    ui_field(:comment_ids,
      label: "Comments",
      order: 4,
      relationship: :comments,
      option_label: :body
    )

    ui_field(:tag_ids, label: "Tags", order: 5, relationship: :tags, option_label: :name)
  end
end

defmodule AshSDUI.TestFixtures.RelationshipArticleNestedUI do
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.RelationshipArticle)

    view(:new, recipe: :form, action: :create_nested)
    view(:edit, recipe: :form, action: :update_nested)

    ui_field(:title, label: "Title", order: 1)
    ui_field(:author_id, label: "Author", order: 2)

    ui_nested_form(:cover, label: "Cover", order: 3)
    ui_nested_form(:comments, label: "Comments", order: 4)
    ui_nested_form(:tags, label: "Tags", order: 5)
  end
end

defmodule AshSDUI.TestFixtures.Visibility do
  use Ash.Type.Enum, values: [:public, :private, :link_only]
end

defmodule AshSDUI.TestFixtures.EnumSelectResource do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  attributes do
    uuid_primary_key(:id)

    # `one_of` on a plain atom attribute -- the shape majestic's automation
    # rule `trigger` uses.
    attribute :trigger, :atom do
      constraints(one_of: [:task_created, :status_changed])
    end

    attribute(:visibility, AshSDUI.TestFixtures.Visibility)

    attribute :tags, {:array, :atom} do
      constraints(items: [one_of: [:urgent, :backlog]])
    end

    attribute(:owner_name, :string)
  end

  actions do
    create :create do
      accept([:trigger, :visibility, :tags, :owner_name])
    end
  end

  sdui do
    default_component("Form.Card@v1")
    ui_field(:trigger, label: "Trigger", order: 1, widget: :select)
    ui_field(:visibility, label: "Visibility", order: 2, widget: :select)
    ui_field(:tags, label: "Tags", order: 3, widget: :multiselect)
    ui_field(:owner_name, label: "Owner", order: 4, widget: :select)
  end
end

defmodule AshSDUI.TestFixtures.NewModeBindingUI do
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource(AshSDUI.TestFixtures.LiveResourcePost)
    view(:new, recipe: :form, action: :create)

    # Record-independent: page context that a create form still needs.
    ui_binding(:sidebar, source: {:assign, :sidebar}, many?: true, default: [])

    # Record-dependent: must fall back to its default rather than error.
    ui_binding(:comments, source: {:relationship, :comments}, many?: true, default: [])
  end
end

defmodule AshSDUI.TestFixtures.DisplayFieldResource do
  use Ash.Resource, domain: nil, extensions: [AshSDUI.Resource]

  attributes do
    uuid_primary_key(:id)
    attribute(:number, :string, public?: true)

    attribute(:stage, :atom,
      constraints: [one_of: [:open, :closed]],
      default: :open,
      public?: true
    )

    attribute(:secret, :string, public?: true)
    attribute(:title, :string, public?: true)
  end

  actions do
    update :update do
      accept([:title])
    end
  end

  sdui do
    ui_field(:number, label: "Number", order: 1, form?: true)
    ui_field(:stage, label: "Stage", order: 2, widget: :select, form?: true)
    ui_field(:secret, label: "Secret", order: 3)
    ui_field(:title, label: "Title", order: 4)
  end
end

defmodule AshSDUI.TestFixtures.ArchivalNote do
  @moduledoc false
  # Stands in for an AshArchival resource: the primary read leaves archived rows out.
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.ArchivalDomain,
    data_layer: Ash.DataLayer.Ets,
    primary_read_warning?: false

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true)
    attribute(:archived_at, :utc_datetime_usec, public?: true)
  end

  actions do
    defaults([:destroy, create: [:title, :archived_at]])

    read :read do
      primary?(true)
      filter(expr(is_nil(archived_at)))
    end

    read(:read_with_archived)
  end
end

defmodule AshSDUI.TestFixtures.ArchivalDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.ArchivalNote)
  end
end
