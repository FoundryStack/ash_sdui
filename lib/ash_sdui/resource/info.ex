defmodule AshSDUI.Resource.Info do
  @moduledoc """
  Introspection API for `AshSDUI.Resource` DSL entities.
  """

  @doc "Reads the `:default_component` option from the sdui block, or nil."
  def default_component(resource) do
    Spark.Dsl.Extension.get_opt(resource, [:sdui], :default_component, nil)
  end

  @doc """
  Returns the Ash resource this module annotates.

  For inline Ash extensions, returns the module itself.
  For standalone UI modules (`use AshSDUI.Resource.Standalone`), returns the `for_resource`.
  """
  def for_resource(module) do
    Spark.Dsl.Extension.get_opt(module, [:sdui], :for_resource, module)
  end

  @doc "Returns the configured gettext backend module, or nil."
  def gettext_backend(module) do
    Spark.Dsl.Extension.get_opt(module, [:sdui], :gettext_backend, nil)
  end

  @doc "Returns the `data-action` prefix of the module's intent controls, or nil."
  def action_prefix(module) do
    Spark.Dsl.Extension.get_opt(module, [:sdui], :action_prefix, nil)
  end

  @doc "Returns the configured gettext domain (default: \"sdui\")."
  def gettext_domain(module) do
    Spark.Dsl.Extension.get_opt(module, [:sdui], :gettext_domain, "sdui")
  end

  @doc """
  Returns the effective `view` entities: derived from the resource, changed by
  matching recipes, and overridden by declared `sdui` metadata.
  """
  def views(module), do: AshSDUI.Declaration.for_module(module).views

  @doc "Reads a named view entity from the sdui block."
  def view(resource, name) do
    resource
    |> views()
    |> Enum.find(&(&1.name == name))
  end

  @doc "Returns the effective `ui_intent` entities (derived, recipes, then declared)."
  def ui_intents(module), do: AshSDUI.Declaration.for_module(module).intents

  @doc """
  Returns the effective `ui_bulk_action` entities: derived from the resource's update and
  destroy actions that take no input (FR-DS-54), then declared. A derived one whose action a
  declared one runs is left out.
  """
  def ui_bulk_actions(module) do
    bulk_actions = AshSDUI.Declaration.for_module(module).bulk_actions

    declared =
      for %{source: source, action: action} <- bulk_actions, source != :derived, do: action

    Enum.reject(bulk_actions, &(&1.source == :derived and &1.action in declared))
  end

  @doc "Returns the effective `ui_field` entities (derived, recipes, then declared)."
  def ui_fields(module), do: AshSDUI.Declaration.for_module(module).fields

  @doc "Reads a named `ui_field` entity from the sdui block."
  def ui_field(resource, name) do
    resource
    |> ui_fields()
    |> Enum.find(&(&1.name == name))
  end

  @doc "Returns the effective `ui_nested_form` entities (derived, recipes, then declared)."
  def ui_nested_forms(module), do: AshSDUI.Declaration.for_module(module).nested_forms

  @doc "Reads a named `ui_nested_form` entity from the sdui block."
  def ui_nested_form(resource, relationship) do
    resource
    |> ui_nested_forms()
    |> Enum.find(&(&1.relationship == relationship))
  end

  @doc "Returns the effective `ui_binding` entities (derived, recipes, then declared)."
  def ui_bindings(module), do: AshSDUI.Declaration.for_module(module).bindings

  @doc "Returns the effective `ui_query` entities (derived, recipes, then declared)."
  def ui_queries(module), do: AshSDUI.Declaration.for_module(module).queries

  @doc "Returns the effective `AshSDUI.Declaration` of a resource or UI module."
  def declaration(module), do: AshSDUI.Declaration.for_module(module)

  @doc """
  Resolves the display label for a DSL entity.

  Priority:
  1. `label`
  2. `label_key` via Gettext when a backend is configured
  3. titleized `name`
  """
  def resolve_label(entity, backend_or_module, domain \\ nil)

  def resolve_label(%{label: label}, _backend_or_module, _domain) when is_binary(label), do: label

  def resolve_label(%{label_key: key} = entity, backend_or_module, domain)
      when is_binary(key) do
    name = Map.get(entity, :name) || Map.get(entity, :relationship)
    {backend, resolved_domain} = resolve_gettext_config(backend_or_module, domain)

    case AshSDUI.I18n.resolve_backend(backend) do
      nil -> to_string(name)
      backend -> AshSDUI.I18n.dgettext(backend, resolved_domain, key)
    end
  end

  def resolve_label(%{name: name}, _backend_or_module, _domain) when not is_nil(name) do
    name |> to_string() |> String.replace("_", " ") |> :string.titlecase() |> to_string()
  end

  def resolve_label(%{relationship: relationship}, backend_or_module, domain),
    do: resolve_label(%{name: relationship}, backend_or_module, domain)

  defp resolve_gettext_config(backend_or_module, override_domain) do
    configured_backend =
      try do
        gettext_backend(backend_or_module)
      rescue
        _ -> nil
      end

    backend =
      configured_backend || Application.get_env(:ash_sdui, :gettext_backend) ||
        AshSDUI.I18n.backend() || backend_or_module

    domain =
      override_domain ||
        try do
          gettext_domain(backend_or_module)
        rescue
          _ -> "sdui"
        end

    {backend, domain}
  end
end
