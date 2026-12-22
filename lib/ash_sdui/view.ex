defmodule AshSDUI.View do
  @moduledoc """
  Generic intermediate representation for an Ash-backed UI view.

  A view resolves resource metadata, query state, bindings, and user intents into
  a compact runtime model.
  """

  alias AshSDUI.Binding
  alias AshSDUI.Context
  alias AshSDUI.Intent
  alias AshSDUI.Layout.Builder
  alias AshSDUI.LayoutRecipe.Registry
  alias AshSDUI.Query
  alias AshSDUI.Runtime.Normalize
  alias AshSDUI.Runtime.RecipeOverrides
  alias AshSDUI.Resource.Info

  defmodule Field do
    @moduledoc "A field of a resolved view: its widget, input source and options."
    defstruct [
      :name,
      :label,
      :widget,
      :type,
      :required,
      :input_source,
      :relationship,
      :relationship_type,
      :option_label,
      :option_value,
      :prompt,
      :read_action,
      :option_filter,
      :option_sort,
      :options,
      :held_options,
      :options_truncated?,
      :option_search,
      :options_error,
      :options_loaded?,
      :multiple?,
      :order,
      :hidden,
      :field_component,
      :filter?,
      :sortable?,
      :format,
      :empty_state,
      :warning,
      :badge?,
      :binding,
      :source,
      :visible_when,
      :editable_when,
      :required_when,
      :readonly_reason,
      readonly?: false
    ]

    @type t :: %__MODULE__{
            name: atom,
            label: String.t(),
            widget: atom | nil,
            type: term,
            required: boolean,
            input_source: :attribute | :argument | :display | nil,
            relationship: atom | nil,
            relationship_type: atom | nil,
            option_label: atom | nil,
            option_value: atom | nil,
            prompt: String.t() | nil,
            read_action: atom | nil,
            option_filter: term,
            option_sort: term,
            options: [{String.t(), term}],
            held_options: [{String.t(), term}] | nil,
            options_truncated?: boolean | nil,
            option_search: String.t() | nil,
            options_error: String.t() | nil,
            options_loaded?: boolean | nil,
            multiple?: boolean,
            order: non_neg_integer,
            hidden: boolean,
            field_component: module | nil,
            filter?: boolean,
            sortable?: boolean,
            format: atom | nil,
            empty_state: String.t() | nil,
            badge?: boolean,
            binding: atom | nil,
            source: term,
            visible_when: term,
            editable_when: term,
            required_when: term,
            readonly?: boolean,
            readonly_reason: String.t() | nil
          }
  end

  defmodule NestedForm do
    @moduledoc "A nested form of a resolved view, built from a relationship."
    defstruct [
      :name,
      :label,
      :relationship,
      :relationship_type,
      :resource,
      :style,
      :allow_add?,
      :allow_remove?,
      :allow_sort?,
      :collapsed_by_default?,
      :interaction_mode,
      :argument,
      :create_action,
      :update_action,
      :lookup_read_action,
      :lookup_update_action,
      :join_action,
      :line_items,
      fields: [],
      nested_forms: []
    ]

    @type t :: %__MODULE__{
            name: atom,
            label: String.t(),
            relationship: atom,
            relationship_type: atom,
            resource: module,
            style: :single | :list | :line_items,
            allow_add?: boolean,
            allow_remove?: boolean,
            allow_sort?: boolean,
            collapsed_by_default?: boolean,
            interaction_mode: atom,
            argument: atom | nil,
            create_action: atom | nil,
            update_action: atom | nil,
            lookup_read_action: atom | nil,
            lookup_update_action: atom | nil,
            join_action: atom | nil,
            line_items: keyword | nil,
            fields: [Field.t()],
            nested_forms: [t()]
          }
  end

  defmodule State do
    @moduledoc """
    The runtime state of a view: query, params, selection, loading, pending and
    optimistic updates, offline mode, errors, refresh metadata and workflow.
    """
    defstruct [
      :query,
      params: %{},
      selected: [],
      loading: %{},
      pending: %{},
      optimistic: %{},
      offline: false,
      errors: %{},
      refresh: %{},
      workflow: %{},
      assigns: %{}
    ]

    @type t :: %__MODULE__{
            query: Query.t() | nil,
            params: map,
            selected: [term],
            loading: map,
            pending: map,
            optimistic: map,
            offline: boolean | term,
            errors: map,
            refresh: map,
            workflow: map,
            assigns: map
          }
  end

  defstruct [
    :resource,
    :ui,
    :name,
    :mode,
    :action,
    :recipe,
    :context,
    fields: [],
    intents: [],
    bindings: [],
    queries: [],
    state: nil,
    nested_forms: [],
    relationships: [],
    assigns: %{},
    refresh: nil,
    workflow: nil,
    optimistic_lock: nil
  ]

  @type mode :: :index | :show | :new | :edit | atom
  @type t :: %__MODULE__{
          resource: module,
          ui: module,
          name: atom,
          mode: mode,
          action: atom | nil,
          recipe: atom,
          context: Context.t(),
          fields: [Field.t()],
          intents: [Intent.t()],
          bindings: [Binding.t()],
          queries: [Query.t()],
          state: State.t() | nil,
          nested_forms: [NestedForm.t()],
          relationships: [term],
          assigns: map,
          refresh: term,
          workflow: term,
          optimistic_lock: AshSDUI.OptimisticLock.t() | nil
        }

  @doc """
  Resolves a resource or standalone UI module into a generic view model.

  This is the primary entry point for generated UIs.
  """
  @spec resolve(module, mode, keyword) :: {:ok, __MODULE__.t()} | {:error, term}
  def resolve(ui, mode, opts \\ []) when is_atom(ui) do
    resource = Info.for_resource(ui)
    view_meta = Info.view(ui, mode)
    action = Keyword.get(opts, :action, view_action(view_meta, mode))
    context = Context.new(Keyword.get(opts, :context))
    params = Normalize.mapify(Keyword.get(opts, :params, %{}))

    recipe_overrides =
      RecipeOverrides.normalize_recipe_overrides(Keyword.get(opts, :recipe_overrides, %{}))

    field_overrides =
      recipe_overrides
      |> Map.get(:fields, %{})
      |> RecipeOverrides.merge_override_maps(Keyword.get(opts, :field_overrides, %{}))

    intent_overrides =
      recipe_overrides
      |> Map.get(:intents, %{})
      |> RecipeOverrides.merge_override_maps(Keyword.get(opts, :intent_overrides, %{}))

    query_schema = resolve_query_schema(ui, view_meta, opts)

    # A report pages and filters through its action (FR-DS-46), not a query of the resource.
    query =
      unless view_meta && view_meta.report do
        params
        |> Query.from_params(query_schema)
        |> Query.put_scope(Keyword.get(opts, :scope))
        |> Query.put_tree(view_meta && view_meta.tree, params)
        |> Query.put_keyset(resource, action)
      end

    fields =
      case view_meta do
        %{report: [_ | _]} ->
          ui |> AshSDUI.Report.fields(view_meta) |> display_fields(ui, resource, :index)

        _ ->
          fields(ui, resource, mode, action)
      end
      |> apply_overrides(field_overrides)

    bindings =
      bindings(ui, resource, mode, query, context,
        load: field_loads(resource, fields) ++ AshSDUI.Sections.loads(ui, mode, params),
        action: view_meta && view_meta.read_action
      )

    view = %__MODULE__{
      resource: resource,
      ui: ui,
      name: mode,
      mode: mode,
      action: action,
      recipe: Keyword.get(opts, :recipe, view_recipe(view_meta, mode)),
      context: context,
      fields: fields,
      nested_forms: nested_forms(ui, mode, action),
      intents:
        ui
        |> intents(resource, mode, context, opts)
        |> apply_overrides(intent_overrides),
      bindings: if(view_meta && view_meta.report, do: [], else: bindings),
      queries: Enum.reject([query], &is_nil/1),
      state: %State{
        query: query,
        params: params,
        refresh: normalize_refresh(view_meta),
        workflow: normalize_workflow(view_meta)
      },
      relationships: Ash.Resource.Info.relationships(resource),
      assigns:
        view_meta
        |> view_assigns(recipe_overrides, Keyword.get(opts, :assigns, %{}), query)
        |> Map.put(:reorder, reorder(view_meta, resource, context))
        |> Map.put(:lines, view_meta && view_meta.lines)
        |> Map.put(:report, AshSDUI.Report.config(ui, resource, view_meta, context, params)),
      refresh: normalize_refresh(view_meta),
      workflow: normalize_workflow(view_meta),
      optimistic_lock:
        AshSDUI.OptimisticLock.config(
          Keyword.get(opts, :optimistic_lock, view_meta && view_meta.optimistic_lock)
        )
    }

    apply_variant_resolvers(view, Keyword.get(opts, :variant_resolvers, []))
  rescue
    error -> {:error, error}
  end

  @doc "Renders a view through the existing recipe system."
  @spec to_layout(t, keyword) :: {:ok, AshSDUI.Layout.Node.t()} | {:error, term}
  def to_layout(%__MODULE__{} = view, opts \\ []) do
    with {:ok, module} <- Registry.fetch(view.recipe) do
      {:ok, module.to_layout(view, opts)}
    end
  end

  @doc "Renders a view through the existing recipe system or raises."
  @spec to_layout!(t, keyword) :: AshSDUI.Layout.Node.t()
  def to_layout!(%__MODULE__{} = view, opts \\ []) do
    case to_layout(view, opts) do
      {:ok, layout} -> layout
      {:error, reason} -> raise ArgumentError, "could not render view layout: #{inspect(reason)}"
    end
  end

  @doc "Renders a view to a renderable tree."
  @spec to_tree(t, keyword) :: {:ok, AshSDUI.Renderer.TreeNode.t()} | {:error, term}
  def to_tree(%__MODULE__{} = view, opts \\ []) do
    with {:ok, layout} <- to_layout(view, opts) do
      {:ok, Builder.to_tree(layout)}
    end
  end

  @doc false
  # The list columns of a resource, for a card tab that lists its rows (FR-DS-39).
  def list_fields(ui, resource), do: fields(ui, resource, :index, nil)

  defp fields(ui, _resource, mode, action) when mode in [:new, :edit] do
    visible_names =
      ui
      |> Info.ui_fields()
      |> Enum.reject(&hidden_for_mode?(&1, mode))
      |> MapSet.new(& &1.name)

    ui
    |> AshSDUI.Form.fields(action)
    |> Enum.filter(&MapSet.member?(visible_names, &1.name))
    |> Enum.map(fn field ->
      source = Enum.find(Info.ui_fields(ui), &(&1.name == field.name))

      %Field{
        name: field.name,
        label: field.label,
        widget: field.widget,
        type: field.type,
        required: field.required,
        input_source: field.input_source,
        relationship: field.relationship,
        relationship_type: field.relationship_type,
        option_label: field.option_label,
        option_value: field.option_value,
        prompt: field.prompt,
        read_action: field.read_action,
        option_filter: field.option_filter,
        option_sort: field.option_sort,
        options: field.options || [],
        multiple?: field.multiple? || false,
        order: (source && source.order) || 0,
        hidden: false,
        field_component: field.field_component,
        filter?: false,
        sortable?: false,
        format: nil,
        empty_state: nil,
        warning: Map.get(field, :warning),
        badge?: false,
        binding: (source && source.binding) || default_field_binding(mode),
        source: source || field,
        visible_when: source && source.visible_when,
        editable_when: source && source.editable_when,
        required_when: source && source.required_when,
        readonly?: Map.get(field, :readonly?, false)
      }
    end)
  end

  defp fields(ui, resource, mode, _action),
    do: ui |> Info.ui_fields() |> display_fields(ui, resource, mode)

  defp display_fields(ui_fields, ui, resource, mode) do
    ui_fields
    |> Enum.reject(&hidden_for_mode?(&1, mode))
    |> Enum.sort_by(& &1.order)
    |> Enum.map(fn field ->
      attribute = Ash.Resource.Info.attribute(resource, field.name)

      %Field{
        name: field.name,
        label: Info.resolve_label(field, ui),
        widget: field.widget || infer_widget(attribute),
        type: attribute && attribute.type,
        required: attribute && attribute.allow_nil? == false,
        input_source: :attribute,
        relationship: nil,
        relationship_type: nil,
        option_label: nil,
        option_value: nil,
        prompt: nil,
        read_action: nil,
        option_filter: nil,
        option_sort: nil,
        options: [],
        multiple?: false,
        order: field.order,
        hidden: field.hidden,
        field_component: field.field_component,
        filter?: field.filter?,
        sortable?: field.sortable?,
        format: field.format,
        empty_state: field.empty_state,
        warning: field.warning,
        badge?: field.badge?,
        binding: field.binding || default_field_binding(mode),
        source: field
      }
    end)
  end

  defp intents(ui, resource, mode, context, opts) do
    paths = screen_paths(resource, opts)
    kind = Keyword.get(opts, :screen_target, :navigate)
    policies? = policy_authorized?(resource)

    ui
    |> Info.ui_intents()
    |> Enum.reject(& &1.hidden)
    |> Enum.reject(&(&1.requires_actor? && is_nil(context.actor)))
    |> Enum.reject(&(&1.target == {:screen, mode}))
    |> Enum.filter(&shown?(&1, policies?, resource, context))
    |> Enum.flat_map(&resolve_screen_target(&1, resource, mode, paths, kind))
    |> Enum.map(&Intent.resolve(&1, ui))
  end

  # `{:screen, mode}` targets resolve against the screen paths of the current
  # layer (FR-DS-10). `:screen_paths` overrides the defaults derived from
  # `:base_path`; a screen without a path drops its intent.
  defp screen_paths(resource, opts) do
    base = Keyword.get(opts, :base_path) || AshSDUI.Routes.base_path(resource)

    %{
      index: base,
      new: AshSDUI.Routes.screen_path(base, :new),
      show: AshSDUI.Routes.screen_path(base, :show),
      edit: AshSDUI.Routes.screen_path(base, :edit),
      root: "",
      served: nil
    }
    |> Map.merge(Map.new(Keyword.get(opts, :screen_paths, %{})))
  end

  defp resolve_screen_target(
         %{target: {:screen, {:based_on, other, key}}} = intent,
         resource,
         mode,
         paths,
         kind
       ) do
    if mode == :show and served?(paths, other) and paths.show do
      [%{intent | target: {kind, based_on_path(resource, other, key, paths)}}]
    else
      []
    end
  end

  defp resolve_screen_target(%{target: {:screen, screen}} = intent, _resource, _mode, paths, kind) do
    case Map.get(paths, screen) do
      nil -> []
      path -> [%{intent | target: {kind, path}}]
    end
  end

  defp resolve_screen_target(intent, _resource, _mode, _paths, _kind), do: [intent]

  defp served?(%{served: nil}, _resource), do: true
  defp served?(%{served: served}, resource), do: resource in served

  # FR-DS-24: open the child layer when the record has a to-many relationship
  # to the other resource on the same key; otherwise open the other resource's
  # create form with the key as a query param.
  defp based_on_path(resource, other, key, paths) do
    child =
      resource
      |> Ash.Resource.Info.public_relationships()
      |> Enum.find(
        &(&1.type == :has_many and &1.destination == other and &1.destination_attribute == key)
      )

    case child do
      nil ->
        collection =
          get_in(paths, [:collections, other]) || paths.root <> "/" <> AshSDUI.Routes.slug(other)

        collection <> "/new?#{key}=:id"

      relationship ->
        paths.show <> "/#{relationship.name}/new"
    end
  end

  defp policy_authorized?(resource) do
    Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(resource)
  rescue
    _ -> false
  end

  defp shown?(_intent, false, _resource, _context), do: true

  defp shown?(intent, true, resource, context),
    do: unavailable?(intent, resource, context) or can_run?(intent, resource, context)

  # An action the application's availability rule turns off stays on the screen, disabled with
  # its reason, even when the policies deny it for the same cause.
  defp unavailable?(%{available_when: nil, target: {:ash_action, action}}, resource, context)
       when is_atom(action),
       do: Intent.app_availability(resource, action, nil, context) != :ok

  defp unavailable?(_intent, _resource, _context), do: false

  # FR-DS-44: the list offers move controls only to an actor the policies may let reorder.
  defp reorder(%{reorder: [_ | _] = reorder}, resource, context) do
    if can_run?(%{action: reorder[:action]}, resource, context), do: Map.new(reorder)
  end

  defp reorder(_view_meta, _resource, _context), do: nil

  @doc false
  # Display-only availability check; Ash still authorizes the action when it runs. Bulk
  # actions (FR-DS-54) show by it too.
  def can_run?(%{action: nil}, _resource, _context), do: true

  def can_run?(%{action: action}, resource, context) do
    # Update/destroy checks need a record; a blank one answers "could this actor ever".
    subject =
      case Ash.Resource.Info.action(resource, action) do
        %{type: type} when type in [:update, :destroy] -> {struct(resource), action}
        _ -> {resource, action}
      end

    Ash.can?(subject, context.actor, tenant: context.tenant, maybe_is: true)
  rescue
    _ -> true
  end

  defp nested_forms(ui, mode, action) when mode in [:new, :edit] do
    ui
    |> AshSDUI.Form.nested_forms(action)
    |> Enum.map(&to_nested_form/1)
  end

  defp nested_forms(_ui, _mode, _action), do: []

  defp to_nested_form(nested_form) do
    %NestedForm{
      name: nested_form.name,
      label: nested_form.label,
      relationship: nested_form.relationship,
      relationship_type: nested_form.relationship_type,
      resource: nested_form.resource,
      style: nested_form.style,
      allow_add?: nested_form.allow_add?,
      allow_remove?: nested_form.allow_remove?,
      allow_sort?: nested_form.allow_sort?,
      collapsed_by_default?: nested_form.collapsed_by_default?,
      interaction_mode: nested_form.interaction_mode,
      argument: nested_form.argument,
      create_action: nested_form.create_action,
      update_action: nested_form.update_action,
      lookup_read_action: nested_form.lookup_read_action,
      lookup_update_action: nested_form.lookup_update_action,
      join_action: nested_form.join_action,
      line_items: nested_form[:line_items],
      fields: Enum.map(nested_form.fields, &struct(Field, &1)),
      nested_forms: Enum.map(nested_form.nested_forms, &to_nested_form/1)
    }
  end

  defp field_loads(resource, fields) do
    fields
    |> Enum.flat_map(&[&1.name, &1.warning])
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Enum.filter(fn name ->
      Ash.Resource.Info.calculation(resource, name) || Ash.Resource.Info.aggregate(resource, name)
    end)
  end

  defp bindings(ui, resource, mode, query, context, read_opts) do
    ui
    |> declared_bindings(resource, mode, query, context)
    |> Enum.map(fn binding ->
      case Binding.Source.canonical_source(binding.source) do
        {:resource, ^resource} ->
          %{
            binding
            | load: Enum.uniq(binding.load ++ read_opts[:load]),
              action: binding.action || read_opts[:action]
          }

        _other ->
          binding
      end
    end)
  end

  defp declared_bindings(ui, resource, mode, query, context) do
    case Info.ui_bindings(ui) do
      [] ->
        [default_binding(resource, mode, query, context)]

      bindings ->
        Enum.map(bindings, fn binding ->
          Binding.resolve(
            %{
              name: binding.name,
              source: binding.source,
              many?: binding.many?,
              query:
                if(binding.query && binding.query == query_name(query),
                  do: query,
                  else: binding.query
                ),
              default: binding.default,
              refresh: Map.get(binding, :refresh),
              update: Map.get(binding, :update)
            },
            context
          )
        end)
    end
  end

  defp normalize_refresh(nil), do: %{}
  defp normalize_refresh(%{refresh: nil}), do: %{}
  defp normalize_refresh(%{refresh: refresh}) when is_map(refresh), do: refresh
  defp normalize_refresh(%{refresh: refresh}), do: %{mode: refresh}

  defp normalize_workflow(nil), do: %{}
  defp normalize_workflow(%{workflow: nil}), do: %{}
  defp normalize_workflow(%{workflow: workflow}) when is_map(workflow), do: workflow
  defp normalize_workflow(%{workflow: workflow}), do: %{state: workflow}

  defp default_binding(resource, :index, query, context) do
    Binding.resolve(
      %{
        name: :collection,
        source: {:resource, resource},
        many?: true,
        query: query
      },
      context
    )
  end

  defp default_binding(resource, mode, query, context) when mode in [:show, :edit] do
    Binding.resolve(
      %{name: :record, source: {:resource, resource}, many?: false, query: query},
      context
    )
  end

  defp default_binding(_resource, :new, _query, context) do
    Binding.resolve(%{name: :record, source: {:subject}, many?: false}, context)
  end

  defp default_binding(resource, _mode, _query, context) do
    Binding.resolve(%{name: :record, source: {:resource, resource}, many?: false}, context)
  end

  defp apply_variant_resolvers(view, []), do: {:ok, view}

  defp apply_variant_resolvers(view, [resolver | rest]) when is_function(resolver, 2) do
    case resolver.(view, view.context) do
      {:ok, %__MODULE__{} = view} -> apply_variant_resolvers(view, rest)
      %__MODULE__{} = view -> apply_variant_resolvers(view, rest)
      {:error, reason} -> {:error, reason}
      other -> {:error, {:invalid_variant_resolver_result, other}}
    end
  end

  defp resolve_query_schema(ui, view_meta, opts) do
    query_name =
      Keyword.get(opts, :query) ||
        (view_meta && Map.get(view_meta, :query)) ||
        if(Enum.empty?(Info.ui_queries(ui)), do: nil, else: :default)

    query_name &&
      Enum.find(Info.ui_queries(ui), fn query ->
        query.name == query_name
      end)
  end

  defp query_name(nil), do: nil
  defp query_name(%Query{name: name}), do: name
  defp query_name(name) when is_atom(name), do: name

  defp view_action(%{action: action}, _mode) when is_atom(action) and not is_nil(action),
    do: action

  defp view_action(%{read_action: action}, mode)
       when mode in [:index, :show] and is_atom(action) and not is_nil(action),
       do: action

  defp view_action(_view, :index), do: :read
  defp view_action(_view, :show), do: :read
  defp view_action(_view, :new), do: :create
  defp view_action(_view, :edit), do: :update
  defp view_action(_view, _mode), do: nil

  defp view_recipe(%{recipe: recipe}, _mode) when is_atom(recipe) and not is_nil(recipe),
    do: recipe

  defp view_recipe(_view, :index), do: :collection
  defp view_recipe(_view, :show), do: :detail
  defp view_recipe(_view, :new), do: :form
  defp view_recipe(_view, :edit), do: :form
  defp view_recipe(_view, mode), do: mode

  defp default_field_binding(mode) when mode in [:index], do: nil
  defp default_field_binding(_mode), do: :record

  defp hidden_for_mode?(field, mode) do
    field.hidden || mode_visible?(field, mode) == false
  end

  defp mode_visible?(field, :index), do: visible_flag(field.index?)
  defp mode_visible?(field, :show), do: visible_flag(field.show?)
  defp mode_visible?(field, mode) when mode in [:new, :edit], do: visible_flag(field.form?)
  defp mode_visible?(_field, _mode), do: true

  defp visible_flag(nil), do: true
  defp visible_flag(value), do: value

  defp infer_widget(%{type: Ash.Type.Atom}), do: :text_input
  defp infer_widget(%{type: Ash.Type.String}), do: :text_input
  defp infer_widget(%{type: :string}), do: :text_input
  defp infer_widget(%{type: :utc_datetime}), do: :datetime
  defp infer_widget(%{type: Ash.Type.UtcDatetime}), do: :datetime
  defp infer_widget(_), do: :text_input

  defp apply_overrides(items, overrides) do
    items
    |> Enum.reduce([], fn item, acc ->
      case Map.get(overrides, item.name, %{}) do
        %{skip?: true} ->
          acc

        override ->
          [struct(item, Map.delete(override, :skip?)) | acc]
      end
    end)
    |> Enum.reverse()
  end

  defp view_assigns(view_meta, recipe_overrides, assigns, query) do
    empty_state = RecipeOverrides.normalize_empty_state(Map.get(recipe_overrides, :empty_state))

    %{
      title: Map.get(recipe_overrides, :title) || (view_meta && view_meta.title),
      empty_state: Map.get(empty_state, :title) || (view_meta && view_meta.empty_state),
      empty_state_body: Map.get(empty_state, :body),
      layout: view_meta && view_meta.layout,
      grid: view_meta && view_meta.grid,
      recipe_overrides: recipe_overrides,
      query: query
    }
    |> Map.merge(assigns)
  end
end
