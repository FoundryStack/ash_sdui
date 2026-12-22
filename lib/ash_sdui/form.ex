defmodule AshSDUI.Form do
  @moduledoc """
  Introspection helpers for building forms from SDUI metadata and Ash actions.
  """

  require Ash.Query

  alias Ash.Changeset.ManagedRelationshipHelpers
  alias AshSDUI.I18n
  alias AshSDUI.Resource.Info
  alias AshSDUI.Runtime.Errors

  @default_option_labels [:name, :title, :label, :username, :email]
  @default_option_limit 50

  @doc """
  Returns ordered field metadata for an action using visible `ui_field`
  definitions that are accepted by that action. A `form?: true` field the
  action does not accept is returned with `input_source: :display` and
  `readonly?: true`, so forms show it without submitting it.
  """
  def fields(resource_or_ui, action_name) do
    resource = Info.for_resource(resource_or_ui)
    action = Ash.Resource.Info.action(resource, action_name)

    accepted = accepted_fields(action)
    arguments = action_arguments(action)
    managed_relationships = managed_relationships(action)

    resource_or_ui
    |> Info.ui_fields()
    |> Enum.reject(& &1.hidden)
    |> Enum.reject(&(&1.form? == false))
    |> Enum.sort_by(& &1.order)
    |> Enum.flat_map(fn field ->
      cond do
        include_field?(field, accepted, arguments, resource, managed_relationships) ->
          [build_field(resource_or_ui, resource, action, field, accepted, managed_relationships)]

        display_field?(field, resource) ->
          [display_field(resource_or_ui, resource, action, field, accepted)]

        true ->
          []
      end
    end)
  end

  defp display_field?(field, resource) do
    field.form? == true and not is_nil(resource) and
      not is_nil(Ash.Resource.Info.field(resource, field.name))
  end

  defp display_field(resource_or_ui, resource, action, field, accepted) do
    resource_or_ui
    |> build_field(resource, action, field, accepted, %{})
    |> Map.merge(%{input_source: :display, required: false, readonly?: true})
  end

  @doc """
  Loads the options of every select field in `fields`.

  At most `:limit` options load (default `config :ash_sdui, :option_limit`,
  else 50); `options_truncated?` says more exist. `:search` maps a field name to
  a term matched against option labels, `:selected` maps a field name to values
  that stay among the options, and `:defer_relationships?` leaves relationship
  options unloaded. A failed load sets `options_error` instead of raising.
  The values `:selected` adds past the limit, the search or the field's
  `option_filter` are also listed in `held_options`.
  """
  def hydrate(resource_or_ui, action_name, fields, opts \\ []) do
    resource = Info.for_resource(resource_or_ui)
    action = Ash.Resource.Info.action(resource, action_name)
    accepted = accepted_fields(action)
    managed_relationships = managed_relationships(action)

    Enum.map(fields, fn field ->
      if relationship_selector?(field) do
        hydrated =
          Map.merge(
            field,
            resolve_relationship_metadata(
              resource_or_ui,
              resource,
              field,
              accepted,
              managed_relationships
            )
          )

        cond do
          hydrated.relationship && opts[:defer_relationships?] ->
            Map.merge(hydrated, %{options: [], options_loaded?: false})

          hydrated.relationship ->
            Map.merge(hydrated, load_relationship_options(resource, hydrated, opts))

          options = enum_options(resource, field) ->
            Map.merge(hydrated, bound_enum_options(options, field, opts))

          true ->
            raise ArgumentError,
                  "generated select widget #{inspect(field.name)} must resolve to a " <>
                    "relationship, an Ash.Type.Enum attribute, or an attribute with " <>
                    "`one_of` constraints"
        end
      else
        field
      end
    end)
  end

  @doc """
  Returns hydrated field metadata for every public argument and accepted
  attribute of an action, using `ui_field` metadata where it exists.
  """
  def action_fields(resource_or_ui, action_name, opts \\ []) do
    resource = Info.for_resource(resource_or_ui)
    action = Ash.Resource.Info.action(resource, action_name)
    ui_fields = Map.new(Info.ui_fields(resource_or_ui), &{&1.name, &1})

    arguments =
      action.arguments
      |> Enum.filter(&Map.get(&1, :public?, true))
      |> Enum.map(& &1.name)

    accepted = Map.get(action, :accept) || []

    (arguments ++ accepted)
    |> Enum.uniq()
    |> Enum.map(&(Map.get(ui_fields, &1) || %AshSDUI.Resource.UiField{name: &1, order: 0}))
    |> Enum.reject(&(&1.hidden || &1.form? == false))
    |> Enum.sort_by(& &1.order)
    |> Enum.map(fn field ->
      built =
        build_field(
          resource_or_ui,
          resource,
          action,
          field,
          accepted_fields(action),
          managed_relationships(action)
        )

      case field.widget || argument_options(action_argument(action, field.name)) do
        options when is_list(options) -> %{built | widget: :select, options: options}
        _widget -> hydrate(resource_or_ui, action_name, [built], opts) |> hd()
      end
    end)
  end

  @doc """
  Returns user-facing messages for errors on an AshPhoenix form that no
  rendered field shows: base errors, errors on unrendered fields, and
  authorization failures anywhere in the form tree. Each message is a
  `{template, vars}` pair passed to `translate`, which translates through
  `AshSDUI.I18n` by default. Authorization failures and unexpected errors
  become plain messages.
  """
  def base_errors(ash_form, shown_fields, translate \\ &translate/1) do
    shown = MapSet.new(shown_fields)
    ash_phoenix_form = Module.concat([AshPhoenix, Form])

    ash_form
    |> ash_phoenix_form.raw_errors(for_path: :all)
    |> Enum.flat_map(fn {path, errors} -> Enum.map(flatten_errors(errors), &{path, &1}) end)
    |> Enum.flat_map(fn {path, error} -> error_messages(path, error, shown) end)
    |> Enum.uniq()
    |> Enum.map(translate)
  end

  defp translate({message, vars}), do: I18n.t(message, vars)

  defp flatten_errors(errors) do
    errors
    |> List.wrap()
    |> Enum.flat_map(fn
      %{errors: nested} = error when is_list(nested) and nested != [] ->
        if is_exception(error) and match?(%Ash.Error.Forbidden{}, error),
          do: [error],
          else: flatten_errors(nested)

      error ->
        [error]
    end)
  end

  defp error_messages(_path, %Ash.Error.Changes.StaleRecord{}, _shown),
    do: [{"Changed by someone else: reload the form", []}]

  defp error_messages(_path, %Ash.Error.Forbidden{}, _shown),
    do: [{"You are not allowed to do that.", []}]

  defp error_messages(_path, %{class: :forbidden}, _shown),
    do: [{"You are not allowed to do that.", []}]

  defp error_messages([], %Ash.Error.Changes.InvalidChanges{fields: fields} = error, _shown)
       when fields in [nil, []] and is_binary(error.message),
       do: [{error.message, error.vars || []}]

  defp error_messages([], error, shown) do
    form_error = Module.concat([AshPhoenix, FormData, Error])

    if is_struct(error) and form_error.impl_for(error) do
      error
      |> form_error.to_form_error()
      |> List.wrap()
      |> Enum.reject(fn entry -> MapSet.member?(shown, elem(entry, 0)) end)
      |> Enum.map(fn
        {_field, message, vars} -> {message, vars}
        {_field, message} -> {message, []}
      end)
    else
      unexpected_error(error)
    end
  end

  defp error_messages(_path, _error, _shown), do: []

  defp unexpected_error(error) when is_exception(error) do
    Errors.log("AshSDUI form error", error)
    [{"Something went wrong. Please try again.", []}]
  end

  defp unexpected_error(_error), do: []

  defp argument_options(nil), do: nil

  defp argument_options(argument) do
    argument
    |> enum_values()
    |> build_enum_options()
  end

  def nested_forms(resource_or_ui, action_name) do
    resource = Info.for_resource(resource_or_ui)
    action = Ash.Resource.Info.action(resource, action_name)

    resolve_nested_forms(resource_or_ui, resource, action, MapSet.new())
  end

  defp infer_widget(%{type: Ash.Type.Atom}), do: :text_input
  defp infer_widget(%{type: Ash.Type.String}), do: :text_input
  defp infer_widget(%{type: :string}), do: :text_input
  defp infer_widget(%{type: :utc_datetime}), do: :datetime
  defp infer_widget(%{type: Ash.Type.UtcDatetime}), do: :datetime
  defp infer_widget(_), do: :text_input

  defp build_field(resource_or_ui, resource, action, field, accepted, managed_relationships)
       when not is_nil(resource) do
    attribute = Ash.Resource.Info.attribute(resource, field.name)
    argument = action_argument(action, field.name)

    relationship =
      resolve_relationship_metadata(
        resource_or_ui,
        resource,
        field,
        accepted,
        managed_relationships
      )

    type = attribute_type(attribute, argument, relationship)
    required = required?(attribute, argument)

    %{
      name: field.name,
      label: Info.resolve_label(field, resource_or_ui),
      widget: relationship[:widget] || field.widget || infer_widget(argument || attribute),
      field_component: field.field_component,
      type: type,
      required: required,
      input_source: input_source(field, accepted),
      relationship: relationship[:relationship],
      relationship_type: relationship[:relationship_type],
      option_label: relationship[:option_label],
      option_value: relationship[:option_value],
      prompt: relationship[:prompt],
      read_action: relationship[:read_action],
      option_filter: field.option_filter,
      option_sort: field.option_sort,
      options: [],
      held_options: [],
      options_truncated?: false,
      option_search: nil,
      options_error: nil,
      options_loaded?: false,
      multiple?: relationship[:multiple?] || false,
      visible_when: Map.get(field, :visible_when),
      editable_when: Map.get(field, :editable_when),
      required_when: Map.get(field, :required_when),
      warning: Map.get(field, :warning)
    }
    |> then(&%{&1 | field_component: AshSDUI.FieldComponents.for_field(&1)})
  end

  defp build_field(_resource_or_ui, _resource, _action, field, _accepted, _managed_relationships),
    do: field

  defp resolve_relationship_metadata(
         resource_or_ui,
         resource,
         field,
         _accepted,
         managed_relationships
       ) do
    case relationship_name(field, resource, managed_relationships) do
      nil ->
        %{
          relationship: nil,
          relationship_type: nil,
          option_label: nil,
          option_value: nil,
          prompt: nil,
          read_action: nil,
          option_filter: nil,
          option_sort: nil,
          multiple?: false,
          widget: field.widget
        }

      relationship_name ->
        relationship = relationship!(resource, relationship_name)
        value_field = relationship_value_field!(field, relationship)

        %{
          relationship: relationship_name,
          relationship_type: relationship.type,
          option_label: field.option_label || default_option_label(relationship.destination),
          option_value: value_field,
          prompt: field.prompt || default_prompt(field, resource_or_ui),
          read_action: field.read_action || default_read_action(relationship.destination),
          multiple?: multiple_relationship?(relationship),
          widget: field.widget || default_relationship_widget(relationship)
        }
    end
  end

  defp load_relationship_options(resource, field, opts) do
    relationship = relationship!(resource, field.relationship)
    destination = relationship.destination
    label_field = field.option_label || default_option_label(destination)
    value_field = field.option_value || relationship_value_field!(field, relationship)
    limit = option_limit(opts)
    search = option_search(opts, field.name)

    read_opts = [
      action: field.read_action || default_read_action(destination),
      actor: opts[:actor],
      tenant: opts[:tenant],
      domain: opts[:domain] || Ash.Resource.Info.domain(destination)
    ]

    to_option = &{option_label(&1, label_field, destination), Map.get(&1, value_field)}

    records =
      destination
      |> Ash.Query.new()
      |> maybe_filter_options(field.option_filter)
      |> maybe_search_options(label_field, search)
      |> maybe_sort_options(field.option_sort)
      |> maybe_load_label(destination, label_field)
      |> Ash.Query.limit(limit + 1)
      |> Ash.read!(read_opts)

    {shown, more} = Enum.split(records, limit)
    options = Enum.map(shown, to_option)
    shown_values = MapSet.new(options, &elem(&1, 1))
    missing = Enum.reject(selected_values(opts, field.name), &MapSet.member?(shown_values, &1))

    held = selected_options(destination, value_field, label_field, missing, read_opts, to_option)

    %{
      options: options ++ held,
      held_options: held,
      options_truncated?: more != [],
      option_search: search,
      options_error: nil,
      options_loaded?: true
    }
  rescue
    error ->
      Errors.log("AshSDUI could not load options for #{inspect(field.name)}", error)

      %{
        options: [],
        held_options: [],
        options_truncated?: false,
        option_search: option_search(opts, field.name),
        options_error: I18n.t("Could not load the options."),
        options_loaded?: true
      }
  end

  defp selected_options(_destination, _value_field, _label_field, [], _read_opts, _to_option),
    do: []

  defp selected_options(destination, value_field, label_field, values, read_opts, to_option) do
    destination
    |> Ash.Query.do_filter([{value_field, [in: values]}])
    |> maybe_load_label(destination, label_field)
    |> Ash.read!(read_opts)
    |> Enum.map(to_option)
  end

  defp bound_enum_options(options, field, opts) do
    search = option_search(opts, field.name)
    limit = option_limit(opts)

    matching =
      if search,
        do: Enum.filter(options, &label_matches?(elem(&1, 0), search)),
        else: options

    {shown, more} = Enum.split(matching, limit)
    shown_values = Enum.map(shown, &elem(&1, 1))
    selected = selected_values(opts, field.name)

    kept =
      Enum.filter(options, fn {_label, value} ->
        value not in shown_values and (value in selected or to_string(value) in selected)
      end)

    %{
      options: shown ++ kept,
      held_options: kept,
      options_truncated?: more != [],
      option_search: search,
      options_error: nil,
      options_loaded?: true
    }
  end

  defp label_matches?(label, search),
    do: String.contains?(String.downcase(label), String.downcase(search))

  defp option_limit(opts) do
    opts[:limit] || Application.get_env(:ash_sdui, :option_limit, @default_option_limit)
  end

  defp option_search(opts, name) do
    case opts |> Keyword.get(:search, %{}) |> Map.get(name) do
      term when is_binary(term) ->
        case String.trim(term) do
          "" -> nil
          term -> term
        end

      _other ->
        nil
    end
  end

  defp selected_values(opts, name) do
    opts
    |> Keyword.get(:selected, %{})
    |> Map.get(name)
    |> List.wrap()
    |> Enum.reject(&(&1 in [nil, ""]))
  end

  @doc "Maps each select field to the values `subject` holds for it."
  def subject_selection(nil, _fields), do: %{}

  def subject_selection(subject, fields) do
    fields
    |> Enum.filter(&relationship_selector?/1)
    |> Map.new(fn field ->
      value =
        if field.input_source == :argument,
          do: field_value(subject, field),
          else: Map.get(subject, field.name)

      {field.name, List.wrap(value)}
    end)
  end

  @doc """
  Loads the options of the `fields` of a nested form whose saved rows are `rows`.

  `options` holds what every row is offered. A value some row already holds that
  is not offered (hidden by `option_filter`, past the limit) goes to
  `held_options`; `row_field/2` gives it back to the row that holds it.
  """
  def hydrate_rows(resource_or_ui, action_name, fields, rows, opts \\ []) do
    selected =
      rows
      |> Enum.map(&subject_selection(&1, fields))
      |> Enum.reduce(%{}, &Map.merge(&1, &2, fn _name, a, b -> Enum.uniq(a ++ b) end))

    resource_or_ui
    |> hydrate(action_name, fields, [selected: selected] ++ opts)
    |> Enum.map(fn
      %{held_options: [_ | _] = held} = field -> %{field | options: field.options -- held}
      field -> field
    end)
  end

  @doc "`field` for one nested row: its options plus the held ones the saved `row` holds."
  def row_field(%{held_options: [_ | _] = held} = field, row) do
    values =
      row |> subject_selection([field]) |> Map.get(field.name, []) |> Enum.map(&to_string/1)

    %{field | options: field.options ++ Enum.filter(held, &(to_string(elem(&1, 1)) in values))}
  end

  def row_field(field, _row), do: field

  def initial_params(subject, fields) do
    fields
    |> Enum.filter(&(&1.input_source == :argument && relationship_selector?(&1)))
    |> Enum.reduce(%{}, fn field, params ->
      case field_value(subject, field) do
        nil -> params
        [] -> params
        value -> Map.put(params, Atom.to_string(field.name), value)
      end
    end)
  end

  def prepare_params(params, fields) do
    Enum.reduce(fields, params || %{}, fn field, acc ->
      if field.widget == :multiselect do
        Map.put_new(acc, Atom.to_string(field.name), [])
      else
        acc
      end
    end)
  end

  defp resolve_nested_forms(_resource_or_ui, resource, nil, _seen) when not is_nil(resource),
    do: []

  defp resolve_nested_forms(resource_or_ui, resource, action, seen) do
    managed_relationships = managed_relationship_specs(action)

    resource_or_ui
    |> Info.ui_nested_forms()
    |> Enum.sort_by(& &1.order)
    |> Enum.flat_map(fn nested_form ->
      case Map.get(managed_relationships, nested_form.relationship) do
        nil ->
          []

        managed ->
          if derived_without_map_input?(nested_form, managed) do
            []
          else
            case build_nested_form(resource_or_ui, resource, nested_form, managed, seen) do
              nil -> []
              built -> [built]
            end
          end
      end
    end)
  end

  defp build_nested_form(resource_or_ui, resource, nested_form, managed, seen) do
    relationship = relationship!(resource, nested_form.relationship)

    sanitized_opts =
      ManagedRelationshipHelpers.sanitize_opts(relationship, normalize_manage_opts(managed.opts))

    interaction_mode =
      nested_form.interaction_mode || infer_interaction_mode(relationship, managed)

    style = nested_form.style || default_nested_style(relationship)
    create_action = destination_action(sanitized_opts, relationship, :create)
    update_action = destination_action(sanitized_opts, relationship, :update)
    lookup_read_action = lookup_read_action(sanitized_opts, relationship)
    lookup_update_action = lookup_update_action(sanitized_opts, relationship)
    join_action = join_action(sanitized_opts, relationship)

    fields =
      relationship.destination
      |> resolve_nested_fields(
        Enum.uniq(Enum.reject([create_action, update_action, lookup_update_action], &is_nil/1))
      )
      |> Enum.reject(&parent_key?(&1, relationship))

    child_seen =
      MapSet.put(seen, {resource, action_name(managed.action), nested_form.relationship})

    children =
      if MapSet.member?(
           child_seen,
           {relationship.destination, update_action || create_action, :__self__}
         ) do
        maybe_join_nested_form(relationship, nested_form, interaction_mode, join_action)
      else
        nested_children =
          resolve_nested_forms(
            relationship.destination,
            relationship.destination,
            nested_action(
              relationship.destination,
              preferred_nested_action(create_action, update_action, lookup_update_action)
            ),
            MapSet.put(
              child_seen,
              {relationship.destination, update_action || create_action, :__self__}
            )
          )

        maybe_join_nested_form(relationship, nested_form, interaction_mode, join_action) ++
          nested_children
      end

    if interaction_mode == :pick_existing and fields == [] and children == [] do
      nil
    else
      %{
        name: nested_form.relationship,
        label: Info.resolve_label(nested_form, resource_or_ui),
        relationship: nested_form.relationship,
        relationship_type: relationship.type,
        resource: relationship.destination,
        style: style,
        allow_add?: allow_add?(nested_form, style, interaction_mode),
        allow_remove?: allow_remove?(nested_form, interaction_mode),
        allow_sort?: allow_sort?(nested_form, style),
        collapsed_by_default?: nested_form.collapsed_by_default?,
        interaction_mode: interaction_mode,
        argument: managed.argument && managed.argument.name,
        create_action: create_action,
        update_action: update_action,
        lookup_read_action: lookup_read_action,
        lookup_update_action: lookup_update_action,
        join_action: join_action,
        line_items: nested_form.line_items,
        fields: fields,
        nested_forms: children
      }
    end
  end

  # Derived nested forms only edit map-typed managed arguments; id-typed ones are
  # derived as relationship pickers instead.
  defp derived_without_map_input?(%{source: :derived}, managed),
    do: not map_argument?(managed.argument && managed.argument.type)

  defp derived_without_map_input?(_nested_form, _managed), do: false

  # The parent's key is set by manage_relationship, so the child form never shows it.
  defp parent_key?(field, %{type: type, destination_attribute: attribute})
       when type in [:has_many, :has_one],
       do: field.name == attribute

  defp parent_key?(_field, _relationship), do: false

  defp maybe_join_nested_form(
         %{type: :many_to_many, through: through},
         nested_form,
         interaction_mode,
         join_action
       )
       when interaction_mode == :many_to_many_with_join and not is_nil(join_action) do
    [
      %{
        name: :_join,
        label: "#{Info.resolve_label(nested_form, through)} Link",
        relationship: :_join,
        relationship_type: :join,
        resource: through,
        style: :single,
        allow_add?: false,
        allow_remove?: false,
        allow_sort?: false,
        collapsed_by_default?: false,
        interaction_mode: :update_inline,
        argument: nil,
        create_action: join_action,
        update_action: join_action,
        lookup_read_action: nil,
        lookup_update_action: nil,
        join_action: nil,
        fields: resolve_nested_fields(through, [join_action]),
        nested_forms: []
      }
    ]
  end

  defp maybe_join_nested_form(_relationship, _nested_form, _interaction_mode, _join_action),
    do: []

  defp resolve_nested_fields(resource_or_ui, action_names) do
    action_names
    |> Enum.flat_map(&fields(resource_or_ui, &1))
    |> Enum.reduce([], fn field, acc ->
      if Enum.any?(acc, &(&1.name == field.name)) do
        acc
      else
        acc ++ [field]
      end
    end)
  end

  defp field_value(subject, %{relationship: nil, name: name}), do: Map.get(subject, name)

  defp field_value(subject, %{
         relationship: relationship_name,
         multiple?: false,
         option_value: option_value
       }) do
    case Map.get(subject, relationship_name) do
      nil -> nil
      record -> Map.get(record, option_value)
    end
  end

  defp field_value(subject, %{
         relationship: relationship_name,
         multiple?: true,
         option_value: option_value
       }) do
    subject
    |> Map.get(relationship_name, [])
    |> List.wrap()
    |> Enum.map(&Map.get(&1, option_value))
  end

  # A `:select` need not be a relationship picker: an attribute constrained to a
  # fixed set of values is just as selectable. Options come from `Ash.Type.Enum`
  # values or from `one_of` constraints, so hosts do not have to restate them.
  defp enum_options(nil, _field), do: nil

  defp enum_options(resource, field) do
    case Ash.Resource.Info.attribute(resource, field.name) do
      nil -> nil
      attribute -> attribute |> enum_values() |> build_enum_options()
    end
  end

  defp enum_values(%{type: type, constraints: constraints}) do
    cond do
      enum_type?(type) ->
        type.values()

      # `{:array, Type}` and `one_of` on a list member both nest one level down.
      match?({:array, _}, type) ->
        {:array, inner} = type

        if enum_type?(inner) do
          inner.values()
        else
          constraints |> Keyword.get(:items, []) |> Keyword.get(:one_of)
        end

      true ->
        Keyword.get(constraints || [], :one_of)
    end
  end

  defp enum_type?(type) do
    is_atom(type) and not is_nil(type) and Code.ensure_loaded?(type) and
      function_exported?(type, :values, 0)
  end

  defp build_enum_options(nil), do: nil
  defp build_enum_options([]), do: nil

  defp build_enum_options(values) do
    Enum.map(values, fn value -> {humanize_option(value), value} end)
  end

  defp humanize_option(value) when is_atom(value),
    do: value |> Atom.to_string() |> humanize_option()

  defp humanize_option(value) when is_binary(value) do
    value |> String.replace(["_", "-"], " ") |> :string.titlecase()
  end

  defp humanize_option(value), do: to_string(value)

  defp relationship_selector?(field) do
    Map.get(field, :relationship) || Map.get(field, :widget) in [:select, :multiselect]
  end

  # A derived field belongs to the actions that accept it or declare it as an argument.
  defp include_field?(%{source: :derived} = field, accepted, arguments, _resource, _managed),
    do: MapSet.member?(accepted, field.name) || MapSet.member?(arguments, field.name)

  defp include_field?(field, accepted, arguments, resource, managed_relationships) do
    MapSet.member?(accepted, field.name) ||
      MapSet.member?(arguments, field.name) ||
      not is_nil(field.relationship) ||
      not is_nil(infer_belongs_to_relationship(resource, field.name)) ||
      not is_nil(Map.get(managed_relationships, field.name))
  end

  # FR-DS-43: a generic action (`type: :action`) has neither `accept` nor `changes`.
  defp accepted_fields(action), do: MapSet.new(Map.get(action || %{}, :accept) || [])

  defp action_arguments(nil), do: MapSet.new()
  defp action_arguments(%{arguments: arguments}), do: MapSet.new(Enum.map(arguments, & &1.name))

  defp action_argument(nil, _name), do: nil

  defp action_argument(%{arguments: arguments}, name) do
    Enum.find(arguments || [], &(&1.name == name))
  end

  defp managed_relationships(action) do
    Enum.reduce(Map.get(action || %{}, :changes) || [], %{}, fn
      %{change: {Ash.Resource.Change.ManageRelationship, opts}}, acc ->
        Map.put(acc, opts[:argument], opts[:relationship])

      _other, acc ->
        acc
    end)
  end

  defp managed_relationship_specs(nil), do: %{}
  defp managed_relationship_specs(%{type: :action}), do: %{}

  defp managed_relationship_specs(%{changes: changes, type: type} = action) do
    Enum.reduce(changes || [], %{}, fn
      %{change: {Ash.Resource.Change.ManageRelationship, change_opts}}, acc ->
        relationship_name = change_opts[:relationship]
        argument_name = change_opts[:argument]
        manage_opts = change_opts[:opts] || []
        argument = action_argument(action, argument_name)

        Map.put(acc, relationship_name, %{
          relationship: relationship_name,
          argument: argument,
          opts: manage_opts,
          action: action,
          action_type: type
        })

      _other, acc ->
        acc
    end)
  end

  defp managed_relationship_specs(changes) when is_list(changes) do
    Enum.reduce(changes, %{}, fn
      %{change: {Ash.Resource.Change.ManageRelationship, change_opts}}, acc ->
        Map.put(acc, change_opts[:relationship], %{
          relationship: change_opts[:relationship],
          opts: change_opts[:opts] || []
        })

      _other, acc ->
        acc
    end)
  end

  defp input_source(field, accepted) do
    if MapSet.member?(accepted, field.name), do: :attribute, else: :argument
  end

  defp relationship_name(field, resource, managed_relationships) do
    field.relationship || infer_belongs_to_relationship(resource, field.name) ||
      Map.get(managed_relationships, field.name)
  end

  defp infer_belongs_to_relationship(resource, field_name) do
    resource
    |> Ash.Resource.Info.relationships()
    |> Enum.find(fn relationship ->
      relationship.type == :belongs_to && relationship.source_attribute == field_name
    end)
    |> case do
      nil -> nil
      relationship -> relationship.name
    end
  end

  defp relationship!(resource, relationship_name) do
    Enum.find(Ash.Resource.Info.relationships(resource), &(&1.name == relationship_name)) ||
      raise ArgumentError,
            "unknown relationship #{inspect(relationship_name)} for #{inspect(resource)}"
  end

  defp relationship_value_field!(field, relationship) do
    field.option_value ||
      case Ash.Resource.Info.primary_key(relationship.destination) do
        [primary_key] ->
          primary_key

        primary_key ->
          raise ArgumentError,
                "relationship selector #{inspect(field.name)} requires option_value for composite primary keys: #{inspect(primary_key)}"
      end
  end

  @doc """
  A record's name in messages: its `name`, `title`, `label`, `username` or `email` attribute
  (the default option label of a picker), else its primary key.
  """
  @spec record_label(struct, module) :: String.t()
  def record_label(record, resource) do
    field = Enum.find(@default_option_labels, &Ash.Resource.Info.attribute(resource, &1))
    option_label(record, field, resource)
  end

  defp default_option_label(resource) do
    Enum.find(@default_option_labels, &Ash.Resource.Info.attribute(resource, &1)) ||
      List.first(Ash.Resource.Info.primary_key(resource)) ||
      raise ArgumentError, "could not infer option_label for #{inspect(resource)}"
  end

  defp default_read_action(resource) do
    resource
    |> Ash.Resource.Info.primary_action!(:read)
    |> Map.get(:name)
  end

  defp maybe_filter_options(query, nil), do: query
  defp maybe_filter_options(query, filter), do: Ash.Query.filter_input(query, filter)

  defp maybe_search_options(query, _label_field, nil), do: query

  defp maybe_search_options(query, label_field, search) do
    term = String.downcase(search)

    Ash.Query.filter(
      query,
      contains(string_downcase(type(^Ash.Expr.ref(label_field), :string)), ^term)
    )
  end

  defp maybe_load_label(query, destination, label_field) do
    if Ash.Resource.Info.calculation(destination, label_field) ||
         Ash.Resource.Info.aggregate(destination, label_field) do
      Ash.Query.load(query, label_field)
    else
      query
    end
  end

  defp maybe_sort_options(query, nil), do: query
  defp maybe_sort_options(query, sort), do: Ash.Query.sort(query, sort)

  defp default_prompt(field, resource_or_ui) do
    AshSDUI.I18n.t("Choose %{label}",
      label: String.downcase(Info.resolve_label(field, resource_or_ui))
    )
  end

  defp default_relationship_widget(%{type: type}) when type in [:belongs_to, :has_one],
    do: :select

  defp default_relationship_widget(_relationship), do: :multiselect

  defp multiple_relationship?(%{type: type}) when type in [:has_many, :many_to_many], do: true
  defp multiple_relationship?(_relationship), do: false

  defp infer_interaction_mode(relationship, managed) do
    argument_type = managed.argument && managed.argument.type

    sanitized_opts =
      ManagedRelationshipHelpers.sanitize_opts(relationship, normalize_manage_opts(managed.opts))

    cond do
      relationship.type == :many_to_many &&
          (ManagedRelationshipHelpers.on_match_destination_actions(sanitized_opts, relationship) ||
             [])
          |> Enum.any?(&match?({:join, _, _}, &1)) ->
        :many_to_many_with_join

      sanitized_opts[:on_lookup] |> unwrap_interaction() == :relate_and_update ->
        :relate_and_update

      map_argument?(argument_type) && ManagedRelationshipHelpers.could_create?(sanitized_opts) &&
          ManagedRelationshipHelpers.could_update?(sanitized_opts) ->
        :create_or_update_inline

      map_argument?(argument_type) && ManagedRelationshipHelpers.could_update?(sanitized_opts) ->
        :update_inline

      map_argument?(argument_type) && ManagedRelationshipHelpers.could_create?(sanitized_opts) ->
        :create_inline

      true ->
        :pick_existing
    end
  end

  defp unwrap_interaction({value, _rest, _more, _keys}), do: value
  defp unwrap_interaction({value, _rest, _more}), do: value
  defp unwrap_interaction(value), do: value

  defp default_nested_style(%{type: type}) when type in [:has_many, :many_to_many], do: :list
  defp default_nested_style(_relationship), do: :single

  defp allow_add?(nested_form, style, interaction_mode)
  defp allow_add?(%{allow_add?: value}, _style, _mode) when is_boolean(value), do: value

  defp allow_add?(_nested_form, style, mode) when style in [:list, :line_items],
    do: mode in [:create_inline, :create_or_update_inline, :many_to_many_with_join]

  defp allow_add?(_nested_form, :single, mode),
    do: mode in [:create_inline, :create_or_update_inline, :many_to_many_with_join]

  defp allow_remove?(nested_form, interaction_mode)
  defp allow_remove?(%{allow_remove?: value}, _mode) when is_boolean(value), do: value
  defp allow_remove?(_nested_form, mode), do: mode != :pick_existing

  defp allow_sort?(nested_form, style)
  defp allow_sort?(%{allow_sort?: value}, _style) when is_boolean(value), do: value
  defp allow_sort?(_nested_form, :list), do: true
  defp allow_sort?(_nested_form, _style), do: false

  defp destination_action(opts, relationship, kind) do
    extractor =
      case kind do
        :create -> &ManagedRelationshipHelpers.on_no_match_destination_actions/2
        :update -> &ManagedRelationshipHelpers.on_match_destination_actions/2
      end

    opts
    |> extractor.(relationship)
    |> List.wrap()
    |> Enum.find_value(fn
      {:destination, action} -> action
      _other -> nil
    end)
  end

  defp join_action(opts, relationship) do
    opts
    |> ManagedRelationshipHelpers.on_match_destination_actions(relationship)
    |> List.wrap()
    |> Enum.find_value(fn
      {:join, action, _keys} -> action
      _other -> nil
    end) ||
      opts
      |> ManagedRelationshipHelpers.on_no_match_destination_actions(relationship)
      |> List.wrap()
      |> Enum.find_value(fn
        {:join, action, _keys} -> action
        _other -> nil
      end)
  end

  defp lookup_read_action(opts, relationship) do
    case ManagedRelationshipHelpers.on_lookup_read_action(opts, relationship) do
      {:destination, action} -> action
      _ -> nil
    end
  end

  defp lookup_update_action(opts, relationship) do
    case ManagedRelationshipHelpers.on_lookup_update_action(opts, relationship) do
      {:destination, action} -> action
      _ -> nil
    end
  end

  defp preferred_nested_action(create_action, update_action, lookup_update_action) do
    update_action || create_action || lookup_update_action
  end

  defp nested_action(_resource, nil), do: nil
  defp nested_action(resource, action_name), do: Ash.Resource.Info.action(resource, action_name)

  defp normalize_manage_opts(opts) do
    case opts[:type] do
      nil -> opts
      type -> Keyword.merge(Ash.Changeset.manage_relationship_opts(type), opts)
    end
  end

  defp map_argument?({:array, :map}), do: true
  defp map_argument?({:array, Ash.Type.Map}), do: true
  defp map_argument?(:map), do: true
  defp map_argument?(Ash.Type.Map), do: true
  defp map_argument?(_), do: false

  defp action_name(nil), do: nil
  defp action_name(%{name: name}), do: name

  defp option_label(record, label_field, destination) do
    case Map.get(record, label_field) do
      nil ->
        destination
        |> Ash.Resource.Info.primary_key()
        |> Enum.map_join(" / ", &to_string(Map.get(record, &1)))

      value ->
        to_string(value)
    end
  end

  defp attribute_type(_attribute, argument, _relationship) when not is_nil(argument),
    do: argument.type

  defp attribute_type(attribute, _argument, _relationship) when not is_nil(attribute),
    do: attribute.type

  defp attribute_type(_attribute, _argument, _relationship), do: nil

  defp required?(_attribute, argument) when not is_nil(argument), do: argument.allow_nil? == false

  defp required?(attribute, _argument) when not is_nil(attribute),
    do: attribute.allow_nil? == false

  defp required?(_attribute, _argument), do: false
end
