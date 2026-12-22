defmodule AshSDUI.Resource do
  @moduledoc """
  Spark DSL extension for annotating Ash resources with compact UI metadata.

  ## Usage as an Ash extension

      use Ash.Resource, extensions: [AshSDUI.Resource]

      sdui do
        default_component "Player.Card@v1"
        view :index, recipe: :collection, read_action: :read
        ui_intent :create, style: :primary, target: {:navigate, "/players/new"}
        ui_field :name, label: "Player Name"
      end

  ## Usage as a standalone UI metadata module

      defmodule MyApp.UI.Resources.PlayerUI do
        use AshSDUI.Resource.Standalone

        sdui do
          for_resource MyApp.Player
          default_component "Player.Card@v1"
          view :index, recipe: :collection, read_action: :read
          ui_intent :create, style: :primary, target: {:navigate, "/players/new"}
          ui_field :name, label: "Player Name"
        end
      end

  See `AshSDUI.Resource.Info` for the introspection API used by generated views.
  """

  @view %Spark.Dsl.Entity{
    name: :view,
    describe: "View-level presentation metadata",
    examples: ["view :index, recipe: :collection, read_action: :read, query: :default"],
    args: [:name],
    target: AshSDUI.Resource.View,
    schema: [
      name: [type: :atom, required: true, doc: "View name such as :index, :show, :new, or :edit"],
      recipe: [type: :atom, doc: "Layout recipe used to render this view"],
      action: [type: :atom, doc: "Ash action backing this view"],
      read_action: [type: :atom, doc: "Read action backing collection/detail views"],
      layout: [type: :atom, doc: "Optional named app layout hint"],
      title: [type: :string, doc: "Default view title"],
      empty_state: [type: :string, doc: "Default empty state copy"],
      query: [type: :atom, doc: "Named query schema used by this view"],
      refresh: [type: :any, doc: "Optional refresh metadata for the view runtime"],
      workflow: [type: :any, doc: "Optional workflow metadata for the view runtime"],
      optimistic_lock: [
        type: {:or, [:atom, :keyword_list]},
        doc:
          "Version attribute, or `[version: attr, by: attr, at: attr]`, checked on form and action dialog submits; see `AshSDUI.OptimisticLock`"
      ],
      grid: [
        type: {:or, [:atom, :keyword_list]},
        doc: "Grid rendered by `recipe: :grid`: `AshSDUI.Grid` options, or a module using it"
      ],
      tree: [
        type: :keyword_list,
        keys: [
          parent: [type: :atom, required: true, doc: "Attribute holding the parent's id"],
          expanded: [
            type: {:in, [:roots, :all]},
            default: :roots,
            doc:
              "`:roots` reads the roots and the children of expanded rows (ids in the URL); `:all` reads every row"
          ]
        ],
        doc: "Draws the list as a tree by a parent reference: indent, expand and collapse"
      ],
      reorder: [
        type: :keyword_list,
        keys: [
          action: [
            type: :atom,
            required: true,
            doc: "Generic action taking `ids`: the movable rows' ids in their new order"
          ],
          fixed: [
            type: :atom,
            doc: "Boolean field; a row where it is true keeps its place and is no destination"
          ]
        ],
        doc: "Move up and move down controls on list rows (FR-DS-44)"
      ],
      lines: [
        type: {:list, {:list, :atom}},
        doc:
          "Draws each list row on several table rows, one per list of field names, for example a debit and a credit line (FR-DS-50)"
      ],
      report: [
        type: :keyword_list,
        keys: [
          action: [
            type: :atom,
            required: true,
            doc:
              "Generic action returning `%{rows: [...], next: cursor | nil}`; its public arguments are the URL filters, `tab` gets the active tab and `after` the cursor"
          ],
          tabs: [
            type: :keyword_list,
            default: [],
            doc:
              "`[name: Resource]`: a tab shows only to an actor who may read `Resource`; the active one is `?tab=`"
          ],
          refresh_on: [
            type: {:list, :any},
            default: [],
            doc:
              "PubSub topics (a string with `{tenant}`, or a remote capture `&Mod.fun/1` of the context returning a topic or topics) whose messages re-read the report"
          ],
          refresh_messages: [
            type: {:list, :atom},
            default: [],
            doc: "Tags of `{tag, payload}` messages on those topics that re-read the report"
          ],
          throttle: [
            type: :pos_integer,
            default: 1000,
            doc: "The report is re-read at most once in this many milliseconds"
          ]
        ],
        doc:
          "Draws a report over a generic action instead of a read of the resource (FR-DS-46 to FR-DS-49)"
      ]
    ],
    transform: {AshSDUI.Resource.View, :transform, []}
  }

  @ui_intent %Spark.Dsl.Entity{
    name: :ui_intent,
    describe: "Generic UI intent metadata",
    examples: ["ui_intent :create, style: :primary, target: {:ash_action, :create}"],
    args: [:name],
    target: AshSDUI.Resource.UiIntent,
    schema: [
      name: [type: :atom, required: true, doc: "Intent name"],
      style: [
        type: :atom,
        doc: "Visual style hint such as :primary or :destructive (default :secondary)"
      ],
      label: [type: :string, doc: "Display label for the intent"],
      label_key: [type: :string, doc: "Gettext message key for the intent label"],
      icon: [type: :string, doc: "Icon name or identifier"],
      component_override: [
        type: :string,
        doc: "Optional component name to render this intent differently"
      ],
      target: [
        type: :any,
        doc:
          "Intent target such as {:ash_action, :publish}, {:navigate, \"/posts/new\"}, or {:event, \"refresh\"}"
      ],
      confirm: [type: {:or, [:boolean, :string]}, doc: "Confirmation flag or message"],
      placement: [
        type: :atom,
        doc: "Preferred placement such as :toolbar, :row, :form_footer, or :inline"
      ],
      requires_actor?: [
        type: :boolean,
        doc: "Whether this intent should be hidden when no actor is present (default false)"
      ],
      action: [
        type: :atom,
        doc:
          "Ash action this intent runs or opens; on policy-authorized resources the intent is dropped when the actor cannot run it"
      ],
      hidden: [
        type: :boolean,
        doc: "Removes a derived or recipe intent from resolved views (default false)"
      ],
      visible_when: [
        type: :any,
        doc:
          "A binding name that must be present, `true`/`false`, or `{:record, field, values}`: visible when the record's field is in `values`"
      ],
      enabled_when: [
        type: :any,
        doc: "Predicate hint for whether the intent should be enabled in the current runtime"
      ],
      loading_when: [
        type: :any,
        doc: "Predicate hint for whether the intent should render in a loading state"
      ],
      refreshes: [
        type: {:list, :atom},
        doc: "Binding names that should refresh after the intent succeeds"
      ],
      available_when: [
        type: :any,
        doc:
          "Record-state rule: a keyword of attribute => allowed value or values, or `{Mod, :fun}`, `{Mod, :fun, args}` or a 2-arity function called with `(record, context)` returning true, false or `{false, reason}`"
      ],
      unavailable: [
        type: {:one_of, [:disable, :hide]},
        default: :disable,
        doc: "How an intent whose `available_when` fails is shown"
      ],
      forbidden: [
        type: {:one_of, [:disable, :hide]},
        doc:
          "How an intent the actor's policies forbid is shown; defaults to `config :ash_sdui, :forbidden`, else to `unavailable`"
      ],
      unavailable_reason: [
        type: :string,
        doc: "Reason shown when `available_when` fails without giving one"
      ]
    ]
  }

  @ui_bulk_action %Spark.Dsl.Entity{
    name: :ui_bulk_action,
    describe: "An update or destroy action run over the records selected on an index view",
    examples: ["ui_bulk_action :archive, action: :archive, label: \"Archive\""],
    args: [:name],
    target: AshSDUI.Resource.UiBulkAction,
    schema: [
      name: [type: :atom, required: true, doc: "Bulk action name sent with the bulk_action event"],
      action: [type: :atom, required: true, doc: "Update or destroy action on the resource"],
      label: [type: :string, doc: "Button label"],
      label_key: [type: :string, doc: "Gettext message key for the button label"],
      style: [type: :atom, default: :secondary, doc: "Visual style hint such as :destructive"],
      confirm: [
        type: {:or, [:boolean, :string]},
        default: true,
        doc: "Confirmation message, true for the default message, or false for none"
      ],
      input: [type: :map, default: %{}, doc: "Input passed to every record's changeset"]
    ]
  }

  @ui_field %Spark.Dsl.Entity{
    name: :ui_field,
    describe: "Generic UI field metadata",
    examples: ["ui_field :name, label: \"Player Name\", order: 1, binding: :record"],
    args: [:name],
    target: AshSDUI.Resource.UiField,
    schema: [
      name: [type: :atom, required: true, doc: "Field name"],
      label: [type: :string, doc: "Display label (takes precedence over label_key)"],
      label_key: [type: :string, doc: "Gettext message key for the field label"],
      icon: [type: :string, doc: "Icon name or identifier"],
      hidden: [type: :boolean, doc: "Whether to hide this field by default (default false)"],
      widget: [
        type:
          {:one_of,
           [
             :text_input,
             :textarea,
             :email,
             :number,
             :checkbox,
             :date,
             :datetime,
             :select,
             :multiselect
           ]},
        doc: "Preferred form widget for generated forms"
      ],
      relationship: [
        type: :atom,
        doc: "Relationship name backing a generated relationship selector"
      ],
      option_label: [
        type: :atom,
        doc: "Destination attribute used for relationship selector option labels"
      ],
      option_value: [
        type: :atom,
        doc: "Destination attribute used for relationship selector option values"
      ],
      prompt: [
        type: :string,
        doc: "Placeholder prompt for generated single-select relationship inputs"
      ],
      read_action: [
        type: :atom,
        doc: "Read action used to load relationship selector options"
      ],
      option_filter: [
        type: :any,
        doc: "Optional Ash filter input applied when loading relationship selector options"
      ],
      option_sort: [
        type: :any,
        doc: "Optional Ash sort applied when loading relationship selector options"
      ],
      field_component: [
        type: :atom,
        doc: "Optional Phoenix component module used to render this field"
      ],
      show?: [type: :boolean, doc: "Whether to show this field on detail views"],
      index?: [type: :boolean, doc: "Whether to show this field on collection views"],
      form?: [
        type: :boolean,
        doc:
          "Whether to show this field on form views; `true` on a field the action does not accept shows it read-only"
      ],
      filter?: [
        type: :boolean,
        doc: "Whether this field can be used as a generated filter (derived from the attribute)"
      ],
      sortable?: [
        type: :boolean,
        doc: "Whether this field can be used as a generated sort (derived from the attribute)"
      ],
      format: [type: :atom, doc: "Named formatter hint"],
      empty_state: [type: :string, doc: "Fallback text when this field is blank"],
      warning: [
        type: :atom,
        doc:
          "Attribute or calculation whose text, when present, shows beside the field on the card and in the form (FR-DS-45)"
      ],
      badge?: [
        type: :boolean,
        doc: "Whether this field prefers badge-style rendering (derived for atom attributes)"
      ],
      binding: [type: :atom, doc: "Binding name this field reads from"],
      visible_when: [
        type: :any,
        doc:
          "Form rule `{Mod, :fun}` or `{Mod, :fun, args}` called with `(field, scope)`; false hides the field"
      ],
      editable_when: [
        type: :any,
        doc:
          "Form rule returning true, false, or `{false, reason}`; a non-editable field renders read-only with the reason"
      ],
      required_when: [
        type: :any,
        doc: "Form rule returning whether the field is marked required for the current form state"
      ],
      order: [
        type: :non_neg_integer,
        doc: "Display order, lower first (derived from attribute order when unset)"
      ]
    ]
  }

  @ui_nested_form %Spark.Dsl.Entity{
    name: :ui_nested_form,
    describe: "Nested relationship form metadata",
    examples: ["ui_nested_form :comments, label: \"Comments\", style: :list"],
    args: [:relationship],
    target: AshSDUI.Resource.UiNestedForm,
    schema: [
      relationship: [type: :atom, required: true, doc: "Relationship name"],
      label: [type: :string, doc: "Display label (takes precedence over label_key)"],
      label_key: [type: :string, doc: "Gettext message key for the nested form label"],
      style: [
        type: {:one_of, [:single, :list, :line_items]},
        doc: "Preferred nested form shape; `:line_items` renders `AshSDUI.Components.LineItems`"
      ],
      line_items: [
        type: :keyword_list,
        doc:
          "Line items options: `compute`, `computed`, `totals`, `bulk`, `paste`, `paste_lookup`, `editable_when`"
      ],
      allow_add?: [
        type: :boolean,
        doc: "Whether generated nested forms should show an add control"
      ],
      allow_remove?: [
        type: :boolean,
        doc: "Whether generated nested forms should show a remove control"
      ],
      allow_sort?: [
        type: :boolean,
        doc: "Whether generated nested forms should show ordering controls"
      ],
      collapsed_by_default?: [
        type: :boolean,
        doc: "Whether the nested form section prefers a collapsed presentation (default false)"
      ],
      interaction_mode: [
        type:
          {:one_of,
           [
             :pick_existing,
             :create_inline,
             :update_inline,
             :create_or_update_inline,
             :relate_and_update,
             :many_to_many_with_join
           ]},
        doc: "Explicit nested relationship interaction mode override"
      ],
      order: [type: :non_neg_integer, doc: "Display order, lower first"]
    ]
  }

  @ui_binding %Spark.Dsl.Entity{
    name: :ui_binding,
    describe: "Named data binding metadata",
    examples: ["ui_binding :record, source: {:resource, MyApp.Post}"],
    args: [:name],
    target: AshSDUI.Resource.UiBinding,
    schema: [
      name: [type: :atom, required: true, doc: "Binding name"],
      source: [
        type: :any,
        required: true,
        doc:
          "Binding source such as {:resource, MyApp.Post}, {:relationship, :comments}, {:poll, {:resource, MyApp.Post}, interval: 5_000}, {:pubsub, \"posts\", source: {:assign, :seed_posts}, event: :post_update, reducer: :stream_event}, or {:stream, {:assign, :items}, key: :id, reducer: :stream_event}"
      ],
      many?: [type: :boolean, doc: "Whether the binding resolves to many records"],
      query: [type: :atom, doc: "Named query schema applied when loading the binding"],
      default: [type: :any, doc: "Fallback value if the binding cannot be resolved"],
      refresh: [
        type: :any,
        doc: "Refresh policy such as :manual, :params, or {:interval, 5_000}"
      ],
      update: [
        type: :any,
        doc: "Update strategy such as :replace, :append, :merge, or :remove"
      ]
    ]
  }

  @ui_query %Spark.Dsl.Entity{
    name: :ui_query,
    describe: "Named query-state metadata",
    examples: ["ui_query :default, search: [:title], sort: [:inserted_at], filters: [:status]"],
    args: [:name],
    target: AshSDUI.Resource.UiQuery,
    schema: [
      name: [type: :atom, required: true, doc: "Query schema name"],
      search: [type: {:list, :atom}, doc: "Fields supported by full-text search"],
      search_action: [
        type: {:or, [:atom, {:tuple, [:atom, :atom]}]},
        doc: """
        A read action that searches, `{:search, :query}` (or `:search`, argument `:query`): a
        typed string reads the list through it with the string as that argument, in the action's
        order and under its limit, instead of a `contains` filter over `search` (FR-DS-55).
        """
      ],
      sort: [type: {:list, :atom}, doc: "Fields supported by generated sorting"],
      filters: [type: {:list, :atom}, doc: "Fields supported by generated filtering"],
      default_sort: [type: :any, doc: "Default sort specification"],
      default_limit: [type: :pos_integer, doc: "Default page size"],
      archived: [
        type: :keyword_list,
        doc: """
        Records marked for deletion (AshArchival or alike). The list reads through the
        resource's primary read, which leaves them out; `?archived=true` (the toggle) reads
        through `read_action` instead, and rows whose `field` is set are muted.
        """,
        keys: [
          read_action: [type: :atom, required: true, doc: "Read that includes archived rows"],
          field: [type: :atom, default: :archived_at, doc: "Set on archived rows"],
          toggle: [type: :boolean, default: true, doc: "Draw the show-archived toggle"]
        ]
      ],
      totals: [
        type: :keyword_list,
        doc: """
        A totals row under the list, `[amount: :sum]`: each field's aggregate (`:sum`, `:count`,
        `:avg`, `:min`, `:max`) over every row the list's filters match, computed in the data
        layer (`Ash.aggregate/3`), not over the page.
        """
      ]
    ]
  }

  @ui_section %Spark.Dsl.Entity{
    name: :ui_section,
    describe: """
    A titled group of fields on the card and the form. Fields in no section come first,
    untitled. A section listed by a `ui_tab` shows on that tab only.
    """,
    examples: [~s(ui_section :main, label: "Main", fields: [:name, :parent_id])],
    args: [:name],
    target: AshSDUI.Resource.UiSection,
    schema: [
      name: [type: :atom, required: true, doc: "Section name"],
      label: [type: :string, doc: "Heading, through the app's gettext"],
      fields: [type: {:list, :atom}, required: true, doc: "Field names in display order"]
    ]
  }

  @ui_tab %Spark.Dsl.Entity{
    name: :ui_tab,
    describe: """
    A card tab: its `sections`, or the rows of a `related` relationship with the screen's
    `intents` above them. The active tab lives in the URL (`?tab=name`); the first is the
    default.
    """,
    examples: [
      ~s(ui_tab :main, label: "Main", sections: [:main]),
      ~s(ui_tab :members, label: "Members", related: :members, intents: [:add_member])
    ],
    args: [:name],
    target: AshSDUI.Resource.UiTab,
    schema: [
      name: [type: :atom, required: true, doc: "Tab name, also its URL value"],
      label: [type: :string, doc: "Tab title, through the app's gettext"],
      sections: [type: {:list, :atom}, default: [], doc: "Sections shown on this tab"],
      related: [type: :atom, doc: "A relationship whose rows the tab lists"],
      intents: [type: {:list, :atom}, default: [], doc: "Screen intents drawn on the tab"]
    ]
  }

  @ui_transitions %Spark.Dsl.Entity{
    name: :ui_transitions,
    describe: """
    Which state machine transitions the screen offers and where. Without it every
    transition is a row intent (`AshSDUI.Recipe.StateMachine`). The chosen transitions
    count as declared, so they stay under `intents :declared`.
    """,
    examples: ["ui_transitions only: [:submit, :approve], placement: :toolbar"],
    target: AshSDUI.Resource.UiTransitions,
    schema: [
      only: [type: {:list, :atom}, doc: "Transitions offered; all when omitted"],
      except: [type: {:list, :atom}, default: [], doc: "Transitions not offered"],
      placement: [type: :atom, doc: "Placement of the transition intents"],
      style: [type: :atom, doc: "Style of the transition intents"]
    ]
  }

  @sdui %Spark.Dsl.Section{
    name: :sdui,
    describe: "SDUI component registration and UI metadata",
    schema: [
      default_component: [
        type: :string,
        doc: "Name of the default SDUI component for this resource"
      ],
      for_resource: [
        type: :atom,
        doc: "The Ash resource this UI module annotates (used in standalone mode)"
      ],
      gettext_backend: [type: :atom, doc: "Gettext backend module for resolving label_key values"],
      action_prefix: [
        type: :string,
        doc:
          "Prefix of the `data-action` attribute of this module's intent controls: `\"<prefix>.<intent>\"`; without it the attribute is `\"sdui:<intent>\"`"
      ],
      intents: [
        type: {:in, [:all, :declared]},
        default: :all,
        doc:
          "`:all` merges declared intents over derived and recipe ones; `:declared` shows only the intents this module declares. A name-only `ui_intent(:name)` keeps a derived or recipe intent with its shape."
      ],
      gettext_domain: [
        type: :string,
        default: "sdui",
        doc: "Gettext domain for label_key lookups"
      ]
    ],
    entities: [
      @view,
      @ui_intent,
      @ui_bulk_action,
      @ui_field,
      @ui_nested_form,
      @ui_binding,
      @ui_query,
      @ui_section,
      @ui_tab,
      @ui_transitions
    ]
  }

  use Spark.Dsl.Extension,
    sections: [@sdui],
    verifiers: [
      AshSDUI.Resource.Verifiers.VerifyActionNames,
      AshSDUI.Resource.Verifiers.VerifyFieldNames,
      AshSDUI.Resource.Verifiers.VerifyIntentPolicies
    ],
    transformers: [AshSDUI.Resource.Transformers.RegisterComponent]
end
