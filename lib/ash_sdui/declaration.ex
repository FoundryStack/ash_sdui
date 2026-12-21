defmodule AshSDUI.Declaration do
  @moduledoc """
  The effective UI declaration of a resource or UI module.

  A declaration is built in three layers, lowest precedence first:

  1. **derived** from Ash introspection (`AshSDUI.Declaration.Derive`)
  2. **recipes**: built-in ones (`AshSDUI.Recipe.StateMachine`), then those
     registered with `config :ash_sdui, recipes: [...]` that match the resource
     (`AshSDUI.Recipe`)
  3. **declared** entities from the inline `sdui` section or a standalone UI
     module

  `ui_transitions` in the `sdui` section chooses the state machine transitions offered and
  their placement; the chosen ones count as declared.

  With `intents :declared` in the `sdui` section only the declared intents stay; a
  name-only `ui_intent(:name)` keeps a lower layer's intent with its shape.

  Entities merge by key (`name`, or `relationship` for nested forms). A declared
  value that is `nil` keeps the lower layer's value. Every entity records where
  its final shape came from in `source`.

  `AshSDUI.Resource.Info` reads all entity lists through `for_module/1`, so the
  merged declaration is the one source of truth for views, forms, intents, and
  components.
  """

  alias AshSDUI.Resource.UiBinding
  alias AshSDUI.Resource.UiBulkAction
  alias AshSDUI.Resource.UiField
  alias AshSDUI.Resource.UiIntent
  alias AshSDUI.Resource.UiNestedForm
  alias AshSDUI.Resource.UiQuery
  alias AshSDUI.Resource.UiSection
  alias AshSDUI.Resource.UiTab
  alias AshSDUI.Resource.UiTransitions
  alias AshSDUI.Resource.View, as: ViewEntity

  defstruct [
    :module,
    :resource,
    :applying,
    fields: [],
    intents: [],
    views: [],
    nested_forms: [],
    queries: [],
    bindings: [],
    bulk_actions: [],
    sections: [],
    tabs: []
  ]

  @type source :: :derived | {:recipe, module} | :declared
  @type t :: %__MODULE__{
          module: module,
          resource: module,
          applying: source | nil,
          fields: [UiField.t()],
          intents: [UiIntent.t()],
          views: [ViewEntity.t()],
          nested_forms: [UiNestedForm.t()],
          queries: [UiQuery.t()],
          bindings: [UiBinding.t()],
          bulk_actions: [UiBulkAction.t()],
          sections: [UiSection.t()],
          tabs: [UiTab.t()]
        }

  @collections [:fields, :intents, :views, :nested_forms, :queries, :bindings, :bulk_actions]

  # Recipes for ecosystem extensions whose DSL already says what the UI needs.
  # They match on DSL data, not on the package, and run before app recipes.
  @builtin_recipes [AshSDUI.Recipe.StateMachine]

  @field_defaults %{hidden: false, order: 0, filter?: false, sortable?: false, badge?: false}
  @intent_defaults %{style: :secondary, requires_actor?: false, hidden: false}
  @nested_form_defaults %{collapsed_by_default?: false, order: 0}

  @doc """
  Returns the cached effective declaration for a resource or UI module.

  The cache key includes the module's BEAM md5, the configured recipe list, and
  the configured gettext backend, so recompiles and config changes rebuild it.
  """
  @spec for_module(module) :: t
  def for_module(module) when is_atom(module) do
    recipes = configured_recipes()
    gettext_backend = Application.get_env(:ash_sdui, :gettext_backend)
    key = {__MODULE__, module, module_md5(module), recipes, gettext_backend}

    case :persistent_term.get(key, nil) do
      nil ->
        declaration = build(module, recipes: recipes, gettext_backend: gettext_backend)
        :persistent_term.put(key, declaration)
        declaration

      declaration ->
        declaration
    end
  end

  @doc """
  Builds the effective declaration without caching.

  Options:

    * `:recipes` - recipe modules to consider (default: `config :ash_sdui, :recipes`)
    * `:gettext_backend` - app-wide gettext backend used for derived labels
      (default: `config :ash_sdui, :gettext_backend`)
  """
  @spec build(module, keyword) :: t
  def build(module, opts \\ []) when is_atom(module) do
    resource = Spark.Dsl.Extension.get_opt(module, [:sdui], :for_resource, module)
    recipes = Keyword.get_lazy(opts, :recipes, &configured_recipes/0)

    gettext_backend =
      Spark.Dsl.Extension.get_opt(module, [:sdui], :gettext_backend, nil) ||
        Keyword.get_lazy(opts, :gettext_backend, fn ->
          Application.get_env(:ash_sdui, :gettext_backend)
        end)

    %__MODULE__{module: module, resource: resource}
    |> merge_layer(
      AshSDUI.Declaration.Derive.derive(resource, gettext_backend: gettext_backend),
      :derived
    )
    |> apply_recipes(resource, @builtin_recipes ++ recipes)
    |> apply_transitions(module, resource)
    |> merge_layer(declared(module), :declared)
    |> keep_intents(Spark.Dsl.Extension.get_opt(module, [:sdui], :intents, :all))
    |> fill_defaults()
    |> put_layout(sdui_entities(module))
  end

  # Sections and tabs arrange the card; only a declaration sets them.
  defp put_layout(declaration, entities) do
    %{
      declaration
      | sections: Enum.filter(entities, &is_struct(&1, UiSection)),
        tabs: Enum.filter(entities, &is_struct(&1, UiTab))
    }
  end

  @doc "Returns the recipe modules configured with `config :ash_sdui, recipes: [...]`."
  @spec configured_recipes() :: [module]
  def configured_recipes, do: Application.get_env(:ash_sdui, :recipes, [])

  ## Recipe helpers

  @doc "Adds a field or merges `attrs` into an existing one."
  @spec put_field(t, atom, keyword | map) :: t
  def put_field(%__MODULE__{} = declaration, name, attrs \\ []),
    do: put_entity(declaration, :fields, UiField, :name, name, attrs)

  @doc "Adds an intent or merges `attrs` into an existing one."
  @spec put_intent(t, atom, keyword | map) :: t
  def put_intent(%__MODULE__{} = declaration, name, attrs \\ []),
    do: put_entity(declaration, :intents, UiIntent, :name, name, attrs)

  @doc "Adds a view or merges `attrs` into an existing one."
  @spec put_view(t, atom, keyword | map) :: t
  def put_view(%__MODULE__{} = declaration, name, attrs \\ []),
    do: put_entity(declaration, :views, ViewEntity, :name, name, attrs)

  @doc "Adds a named query or merges `attrs` into an existing one."
  @spec put_query(t, atom, keyword | map) :: t
  def put_query(%__MODULE__{} = declaration, name, attrs \\ []),
    do: put_entity(declaration, :queries, UiQuery, :name, name, attrs)

  @doc "Adds a nested form or merges `attrs` into an existing one."
  @spec put_nested_form(t, atom, keyword | map) :: t
  def put_nested_form(%__MODULE__{} = declaration, relationship, attrs \\ []),
    do: put_entity(declaration, :nested_forms, UiNestedForm, :relationship, relationship, attrs)

  @doc "Removes a field."
  @spec drop_field(t, atom) :: t
  def drop_field(%__MODULE__{} = declaration, name), do: drop(declaration, :fields, :name, name)

  @doc "Removes an intent."
  @spec drop_intent(t, atom) :: t
  def drop_intent(%__MODULE__{} = declaration, name), do: drop(declaration, :intents, :name, name)

  @doc "Removes a view."
  @spec drop_view(t, atom) :: t
  def drop_view(%__MODULE__{} = declaration, name), do: drop(declaration, :views, :name, name)

  @doc "Returns a named field, intent, or view."
  @spec get(t, :fields | :intents | :views | :queries, atom) :: struct | nil
  def get(%__MODULE__{} = declaration, collection, name) when collection in @collections do
    declaration |> Map.fetch!(collection) |> Enum.find(&(Map.get(&1, :name) == name))
  end

  ## Internals

  defp apply_recipes(declaration, resource, recipes) do
    Enum.reduce(recipes, declaration, fn recipe, acc ->
      if Code.ensure_loaded?(recipe) and recipe.match?(resource) do
        %__MODULE__{} =
          contributed = recipe.contribute(%{acc | applying: {:recipe, recipe}}, resource)

        %{contributed | applying: nil}
      else
        acc
      end
    end)
  end

  defp apply_transitions(declaration, module, resource) do
    case module |> sdui_entities() |> Enum.filter(&is_struct(&1, UiTransitions)) |> List.last() do
      nil ->
        declaration

      choice ->
        all = resource |> AshSDUI.Recipe.StateMachine.transitions() |> Enum.map(& &1.action)
        offered = (choice.only || all) -- choice.except

        set =
          Enum.reject([placement: choice.placement, style: choice.style], &is_nil(elem(&1, 1)))

        intents =
          Enum.flat_map(declaration.intents, fn intent ->
            cond do
              intent.name not in all -> [intent]
              intent.name in offered -> [intent |> struct(set) |> stamp(:declared)]
              true -> []
            end
          end)

        %{declaration | intents: intents}
    end
  end

  defp keep_intents(declaration, :all), do: declaration

  defp keep_intents(declaration, :declared),
    do: %{declaration | intents: Enum.filter(declaration.intents, &(&1.source == :declared))}

  defp sdui_entities(module) do
    Spark.Dsl.Extension.get_entities(module, [:sdui]) || []
  rescue
    _ -> []
  end

  defp declared(module) do
    entities = sdui_entities(module)

    %{
      fields: Enum.filter(entities, &is_struct(&1, UiField)),
      intents: Enum.filter(entities, &is_struct(&1, UiIntent)),
      views: Enum.filter(entities, &is_struct(&1, ViewEntity)),
      nested_forms: Enum.filter(entities, &is_struct(&1, UiNestedForm)),
      queries: Enum.filter(entities, &is_struct(&1, UiQuery)),
      bindings: Enum.filter(entities, &is_struct(&1, UiBinding)),
      bulk_actions: Enum.filter(entities, &is_struct(&1, UiBulkAction))
    }
  end

  defp merge_layer(declaration, layer, source) do
    Enum.reduce(@collections, declaration, fn collection, acc ->
      key = key_for(collection)

      merged =
        Enum.reduce(Map.get(layer, collection, []), Map.fetch!(acc, collection), fn entity,
                                                                                    list ->
          upsert(list, key, stamp(entity, source))
        end)

      Map.put(acc, collection, merged)
    end)
  end

  # `UiBinding.source` is the binding's data source, not provenance.
  defp stamp(%UiBinding{} = binding, _source), do: binding
  defp stamp(entity, source), do: %{entity | source: source}

  defp put_entity(declaration, collection, struct_module, key, value, attrs) do
    source = declaration.applying || :declared
    entity = stamp(struct(struct_module, [{key, value} | Enum.to_list(attrs)]), source)

    Map.update!(declaration, collection, fn list ->
      case Enum.find_index(list, &(Map.get(&1, key) == value)) do
        nil ->
          list ++ [entity]

        index ->
          List.update_at(list, index, fn existing ->
            existing |> struct(Enum.to_list(attrs)) |> stamp(source)
          end)
      end
    end)
  end

  defp drop(declaration, collection, key, value) do
    Map.update!(declaration, collection, fn list ->
      Enum.reject(list, &(Map.get(&1, key) == value))
    end)
  end

  defp upsert(list, key, entity) do
    value = Map.get(entity, key)

    case Enum.find_index(list, &(Map.get(&1, key) == value)) do
      nil -> list ++ [entity]
      index -> List.update_at(list, index, &overlay(&1, entity))
    end
  end

  # Values set on `high` win; `nil` keeps the lower layer's value. `label` and
  # `label_key` are one choice: a higher `label_key` replaces a lower `label`.
  defp overlay(low, high) do
    merged =
      high
      |> Map.from_struct()
      |> Enum.reduce(low, fn
        {:__spark_metadata__, value}, acc -> Map.put(acc, :__spark_metadata__, value)
        {_key, nil}, acc -> acc
        {key, value}, acc -> Map.put(acc, key, value)
      end)

    merged =
      if Map.get(high, :label_key) && is_nil(Map.get(high, :label)),
        do: Map.put(merged, :label, nil),
        else: merged

    retarget(merged, low, high)
  end

  # An intent given a new target runs what the target says, not the lower layer's action:
  # a declared `{:event, _}` intent is not checked against the derived action's policies.
  defp retarget(%UiIntent{} = merged, low, %{target: target, action: nil})
       when not is_nil(target) and target != low.target do
    case target do
      {:ash_action, action} when is_atom(action) -> %{merged | action: action}
      _other -> %{merged | action: nil}
    end
  end

  defp retarget(merged, _low, _high), do: merged

  defp fill_defaults(declaration) do
    %{
      declaration
      | fields: Enum.map(declaration.fields, &fill(&1, @field_defaults)),
        intents: Enum.map(declaration.intents, &fill(&1, @intent_defaults)),
        nested_forms: Enum.map(declaration.nested_forms, &fill(&1, @nested_form_defaults))
    }
  end

  defp fill(entity, defaults) do
    Enum.reduce(defaults, entity, fn {key, default}, acc ->
      if is_nil(Map.get(acc, key)), do: Map.put(acc, key, default), else: acc
    end)
  end

  defp key_for(:nested_forms), do: :relationship
  defp key_for(_collection), do: :name

  defp module_md5(module) do
    if Code.ensure_loaded?(module), do: module.module_info(:md5), else: nil
  end
end
