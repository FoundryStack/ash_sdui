defmodule AshSDUI.Declaration.Derive do
  @moduledoc """
  Derives a UI declaration from Ash resource introspection.

  Nothing here is configured: every value is read from the resource's
  attributes, identities, actions, arguments, and relationships. See
  `docs/explanation/derived_screens.md` for the rules.
  """

  alias AshSDUI.Resource.UiBulkAction
  alias AshSDUI.Resource.UiField
  alias AshSDUI.Resource.UiIntent
  alias AshSDUI.Resource.UiNestedForm
  alias AshSDUI.Resource.UiQuery
  alias AshSDUI.Resource.View, as: ViewEntity

  @derived_order_base 1000

  @string_types [Ash.Type.String, Ash.Type.CiString]
  @datetime_types [
    Ash.Type.UtcDatetime,
    Ash.Type.UtcDatetimeUsec,
    Ash.Type.DateTime,
    Ash.Type.NaiveDatetime
  ]
  @sortable_types @string_types ++
                    @datetime_types ++
                    [
                      Ash.Type.Integer,
                      Ash.Type.Float,
                      Ash.Type.Decimal,
                      Ash.Type.Date,
                      Ash.Type.Atom,
                      Ash.Type.Boolean
                    ]
  @filter_types [Ash.Type.Boolean, Ash.Type.Atom]
  @id_types [Ash.Type.UUID, Ash.Type.UUIDv7, Ash.Type.Integer, Ash.Type.String]

  @doc """
  Returns derived entity lists for `resource`.

  Returns empty lists for modules that are not Ash resources.
  """
  @spec derive(module, keyword) :: %{atom => list}
  def derive(resource, opts \\ []) do
    if ash_resource?(resource) do
      gettext? = not is_nil(Keyword.get(opts, :gettext_backend))
      identity_keys = identity_keys(resource)
      foreign_keys = foreign_keys(resource)
      attributes = attributes(resource)
      read = action_of_type(resource, :read)
      computed = computed(resource)

      %{
        fields:
          field_entities(attributes, identity_keys, foreign_keys, gettext?) ++
            computed_entities(computed, gettext?) ++
            picker_entities(resource, gettext?),
        queries:
          query_entities(read, attributes, identity_keys, computed, search_action(resource)),
        views: view_entities(resource),
        intents: intent_entities(resource),
        nested_forms: nested_form_entities(resource, gettext?),
        bindings: [],
        bulk_actions: bulk_entities(resource)
      }
    else
      %{
        fields: [],
        queries: [],
        views: [],
        intents: [],
        nested_forms: [],
        bindings: [],
        bulk_actions: []
      }
    end
  end

  @doc "Humanizes an atom or string: `:published_at` -> `\"Published at\"`."
  @spec humanize(atom | String.t()) :: String.t()
  def humanize(name) do
    name
    |> to_string()
    |> String.trim_trailing("_id")
    |> String.replace("_", " ")
    |> String.capitalize()
  end

  @doc "Returns the singular display name of a resource: `MyApp.BlogPost` -> `\"Blog post\"`."
  @spec resource_name(module) :: String.t()
  def resource_name(resource) do
    resource |> Module.split() |> List.last() |> Macro.underscore() |> humanize()
  end

  @doc "Naive English pluralization used for derived titles and route slugs."
  @spec pluralize(String.t()) :: String.t()
  def pluralize(word) do
    cond do
      String.ends_with?(word, ["ss", "sh", "ch", "x", "s", "z"]) -> word <> "es"
      Regex.match?(~r/[^aeiou]y$/, word) -> String.slice(word, 0..-2//1) <> "ies"
      true -> word <> "s"
    end
  end

  ## Fields

  defp attributes(resource) do
    primary_key = Ash.Resource.Info.primary_key(resource)

    resource
    |> Ash.Resource.Info.public_attributes()
    |> Enum.reject(&(&1.name in primary_key))
    |> Enum.reject(&Map.get(&1, :sensitive?, false))
  end

  defp field_entities(attributes, identity_keys, foreign_keys, gettext?) do
    attributes
    |> Enum.with_index(1)
    |> Enum.map(fn {attribute, index} ->
      foreign_key? = attribute.name in foreign_keys

      label(
        %UiField{
          name: attribute.name,
          order: @derived_order_base + index,
          widget: widget(attribute),
          index?: if(foreign_key?, do: false),
          filter?: filterable?(attribute, identity_keys),
          sortable?: sortable?(attribute),
          badge?: if(base_type(attribute.type) == Ash.Type.Atom, do: true)
        },
        attribute.name,
        Map.get(attribute, :description),
        gettext?
      )
    end)
  end

  # FR-DS-52: public aggregates and calculations without required arguments are list and card
  # columns. An aggregate sorts when the data layer sorts by aggregates; a calculation only
  # when it is an expression the data layer can sort by.
  defp computed(resource) do
    aggregates =
      for aggregate <- Ash.Resource.Info.public_aggregates(resource),
          do: {aggregate, Ash.DataLayer.data_layer_can?(resource, :aggregate_sort)}

    calculations =
      for calculation <- Ash.Resource.Info.public_calculations(resource),
          not requires_input?(calculation),
          do: {calculation, expression_sort?(resource, calculation)}

    aggregates ++ calculations
  end

  defp expression_sort?(resource, %{calculation: {module, _opts}}) do
    Ash.Resource.Calculation.has_expression?(module) and
      Ash.DataLayer.data_layer_can?(resource, :expression_calculation_sort)
  end

  defp computed_entities(computed, gettext?) do
    computed
    |> Enum.with_index(1)
    |> Enum.map(fn {{field, sortable?}, index} ->
      label(
        %UiField{
          name: field.name,
          order: @derived_order_base + 300 + index,
          sortable?: if(sortable?, do: true)
        },
        field.name,
        Map.get(field, :description),
        gettext?
      )
    end)
  end

  # Id-typed managed-relationship arguments of the primary create/update become
  # relationship pickers. Map-typed ones become nested forms instead.
  defp picker_entities(resource, gettext?) do
    [:create, :update]
    |> Enum.map(&action_of_type(resource, &1))
    |> Enum.reject(&is_nil/1)
    |> Enum.flat_map(&managed_arguments/1)
    |> Enum.reject(fn {argument, _relationship} -> map_type?(argument.type) end)
    |> Enum.filter(fn {argument, _relationship} -> id_type?(argument.type) end)
    |> Enum.uniq_by(fn {argument, _relationship} -> argument.name end)
    |> Enum.with_index(1)
    |> Enum.map(fn {{argument, relationship}, index} ->
      label(
        %UiField{
          name: argument.name,
          relationship: relationship,
          order: @derived_order_base + 500 + index,
          index?: false,
          show?: false
        },
        relationship,
        Map.get(argument, :description),
        gettext?
      )
    end)
  end

  defp label(entity, name, description, gettext?) do
    cond do
      is_binary(description) and description != "" -> %{entity | label: description}
      gettext? -> %{entity | label_key: humanize(name)}
      true -> %{entity | label: humanize(name)}
    end
  end

  defp widget(attribute) do
    type = base_type(attribute.type)

    cond do
      type == Ash.Type.Boolean -> :checkbox
      type in @datetime_types -> :datetime
      attribute.name == :email -> :email
      true -> nil
    end
  end

  defp filterable?(attribute, identity_keys) do
    if base_type(attribute.type) in @filter_types or attribute.name in identity_keys,
      do: true
  end

  defp sortable?(attribute) do
    if base_type(attribute.type) in @sortable_types, do: true
  end

  ## Query

  defp query_entities(nil, _attributes, _identity_keys, _computed, _search_action), do: []

  defp query_entities(_read, attributes, identity_keys, computed, search_action) do
    search =
      attributes
      |> Enum.filter(&(base_type(&1.type) in @string_types))
      |> Enum.map(& &1.name)

    sort =
      Enum.map(Enum.filter(attributes, &sortable?/1), & &1.name) ++
        for {field, true} <- computed, do: field.name

    filters = attributes |> Enum.filter(&filterable?(&1, identity_keys)) |> Enum.map(& &1.name)

    [
      %UiQuery{
        name: :default,
        search: search,
        search_action: search_action,
        sort: sort,
        filters: filters
      }
    ]
  end

  # A read action named `:search` whose one argument is a string searches the list (FR-DS-55).
  defp search_action(resource) do
    case Ash.Resource.Info.action(resource, :search) do
      %{type: :read, arguments: [%{name: argument, type: type}]} ->
        if base_type(type) in @string_types, do: {:search, argument}

      _other ->
        nil
    end
  end

  ## Views

  defp view_entities(resource) do
    name = resource_name(resource)
    read = action_of_type(resource, :read)
    create = action_of_type(resource, :create)
    update = action_of_type(resource, :update)

    [
      read &&
        %ViewEntity{
          name: :index,
          recipe: :collection,
          read_action: read.name,
          title: pluralize(name),
          query: :default
        },
      read && %ViewEntity{name: :show, recipe: :detail, read_action: read.name, title: name},
      create &&
        %ViewEntity{
          name: :new,
          recipe: :form,
          action: create.name,
          title: "New " <> String.downcase(name)
        },
      update &&
        %ViewEntity{
          name: :edit,
          recipe: :form,
          action: update.name,
          title: "Edit " <> String.downcase(name)
        }
    ]
    |> Enum.reject(&is_nil/1)
  end

  ## Intents

  defp intent_entities(resource) do
    name = String.downcase(resource_name(resource))
    read = action_of_type(resource, :read)
    create = action_of_type(resource, :create)
    update = action_of_type(resource, :update)
    destroy = action_of_type(resource, :destroy)
    screen_actions = Enum.reject([read, create, update, destroy], &is_nil/1)

    screens =
      [
        create &&
          %UiIntent{
            name: create.name,
            label: "New " <> name,
            style: :primary,
            placement: :toolbar,
            target: {:screen, :new},
            action: create.name
          },
        read &&
          %UiIntent{
            name: :show,
            label: "View",
            placement: :row,
            target: {:screen, :show},
            action: read.name
          },
        update &&
          %UiIntent{
            name: update.name,
            label: "Edit",
            placement: :row,
            target: {:screen, :edit},
            action: update.name
          },
        destroy &&
          %UiIntent{
            name: destroy.name,
            label: "Delete",
            style: :destructive,
            placement: :row,
            target: {:event, "delete"},
            confirm: "Delete this #{name}?",
            action: destroy.name
          }
      ]
      |> Enum.reject(&is_nil/1)

    others =
      resource
      |> Ash.Resource.Info.actions()
      |> Enum.reject(&(&1 in screen_actions))
      |> Enum.filter(&(&1.type in [:update, :destroy, :action]))
      |> Enum.filter(&Map.get(&1, :public?, true))
      |> Enum.reject(&requires_input?/1)
      |> Enum.map(fn action ->
        %UiIntent{
          name: action.name,
          label: humanize(action.name),
          style: if(action.type == :destroy, do: :destructive),
          placement: if(action.type == :action, do: :toolbar, else: :row),
          target: {:ash_action, action.name},
          confirm: if(action.type == :destroy, do: "#{humanize(action.name)} this #{name}?"),
          action: action.name
        }
      end)

    screens ++ others ++ based_on_intents(resource)
  end

  # FR-DS-24: a create of another resource in the same domain that accepts the
  # key of a `belongs_to` to this resource is a "create based on" flow. The
  # intent resolves on show screens only (`AshSDUI.View`).
  defp based_on_intents(resource) do
    resource
    |> domain_resources()
    |> Enum.reject(&(&1 == resource))
    |> Enum.flat_map(fn other ->
      accepted = accepted(action_of_type(other, :create))

      other
      |> Ash.Resource.Info.relationships()
      |> Enum.filter(
        &(&1.type == :belongs_to and &1.destination == resource and
            &1.source_attribute in accepted)
      )
      |> Enum.take(1)
      |> Enum.map(fn relationship ->
        %UiIntent{
          name: :"new_#{singular(other)}",
          label: "New " <> String.downcase(resource_name(other)),
          placement: :toolbar,
          target: {:screen, {:based_on, other, relationship.source_attribute}}
        }
      end)
    end)
  end

  defp accepted(nil), do: []
  defp accepted(action), do: Map.get(action, :accept) || []

  defp domain_resources(resource) do
    case Ash.Resource.Info.domain(resource) do
      nil -> []
      domain -> Ash.Domain.Info.resources(domain)
    end
  rescue
    _ -> []
  end

  @doc "Returns the singular snake name of a resource: `MyApp.BlogPost` -> `\"blog_post\"`."
  @spec singular(module) :: String.t()
  def singular(resource), do: resource |> Module.split() |> List.last() |> Macro.underscore()

  defp requires_input?(action) do
    Enum.any?(Map.get(action, :arguments) || [], fn argument ->
      argument.allow_nil? == false and is_nil(Map.get(argument, :default))
    end)
  end

  ## Bulk actions

  # FR-DS-54: an update that takes no input (it accepts nothing and needs no argument) and a
  # destroy that needs no argument run over the selected rows of the list.
  defp bulk_entities(resource) do
    for action <- Ash.Resource.Info.actions(resource),
        action.type == :destroy or (action.type == :update and action.accept == []),
        Map.get(action, :public?, true),
        not requires_input?(action) do
      %UiBulkAction{
        name: action.name,
        action: action.name,
        label: humanize(action.name),
        style: if(action.type == :destroy, do: :destructive, else: :secondary),
        confirm: true,
        input: %{}
      }
    end
  end

  ## Nested forms

  defp nested_form_entities(resource, gettext?) do
    resource
    |> Ash.Resource.Info.actions()
    |> Enum.filter(&(&1.type in [:create, :update]))
    |> Enum.flat_map(&managed_arguments/1)
    |> Enum.filter(fn {argument, _relationship} -> map_type?(argument.type) end)
    |> Enum.uniq_by(fn {_argument, relationship} -> relationship end)
    |> Enum.with_index(1)
    |> Enum.map(fn {{_argument, relationship}, index} ->
      label(
        %UiNestedForm{relationship: relationship, order: @derived_order_base + index},
        relationship,
        nil,
        gettext?
      )
    end)
  end

  ## Introspection helpers

  @doc false
  def action_of_type(resource, type) do
    Ash.Resource.Info.primary_action(resource, type) ||
      case Enum.filter(Ash.Resource.Info.actions(resource), &(&1.type == type)) do
        [action] -> action
        _ -> nil
      end
  end

  defp managed_arguments(action) do
    Enum.flat_map(Map.get(action, :changes) || [], fn
      %{change: {Ash.Resource.Change.ManageRelationship, opts}} ->
        case Enum.find(action.arguments || [], &(&1.name == opts[:argument])) do
          nil -> []
          argument -> [{argument, opts[:relationship]}]
        end

      _other ->
        []
    end)
  end

  defp identity_keys(resource) do
    resource
    |> Ash.Resource.Info.identities()
    |> Enum.flat_map(& &1.keys)
    |> Enum.uniq()
  end

  defp foreign_keys(resource) do
    resource
    |> Ash.Resource.Info.relationships()
    |> Enum.filter(&(&1.type == :belongs_to))
    |> Enum.map(& &1.source_attribute)
  end

  defp base_type({:array, _type}), do: :array
  defp base_type(type), do: Ash.Type.get_type(type)

  defp map_type?({:array, type}), do: map_type?(type)
  defp map_type?(type), do: Ash.Type.get_type(type) in [Ash.Type.Map, Ash.Type.Struct]

  defp id_type?({:array, type}), do: id_type?(type)
  defp id_type?(type), do: Ash.Type.get_type(type) in @id_types

  defp ash_resource?(module) do
    Code.ensure_loaded?(module) and Ash.Resource.Info.resource?(module)
  end
end
