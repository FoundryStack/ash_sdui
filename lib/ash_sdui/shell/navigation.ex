defmodule AshSDUI.Shell.Navigation do
  @moduledoc """
  Menu and breadcrumbs derived from the routes config (FR-DS-21).

  There is no navigation registry: an area is a section, a served resource is
  an item in area order, and an item whose read action the actor cannot run
  (resources with `Ash.Policy.Authorizer`) is hidden. A resource's area is its
  domain unless `screens:` names another; its label is the `screens:` title, else
  the index view title, else the plural resource name.
  """

  alias AshSDUI.Declaration
  alias AshSDUI.Declaration.Derive
  alias AshSDUI.Routes
  alias AshSDUI.Shell.Layer

  @type item :: %{resource: module, key: String.t(), label: String.t(), path: String.t()}
  @type section :: %{title: String.t(), area: term, domain: module | nil, items: [item]}

  @doc "Returns menu sections for `config`, filtered for the actor in `context`."
  @spec menu(map, map) :: [section]
  def menu(config, context), do: sections(config, &readable?(&1, context))

  @doc "Returns every section of `config` with every served resource, unfiltered."
  @spec sections(map, (module -> boolean)) :: [section]
  def sections(config, keep? \\ fn _resource -> true end) do
    config
    |> Routes.served_resources()
    |> Enum.filter(keep?)
    |> Enum.group_by(&area(config, &1))
    |> Enum.sort_by(fn {area, _} -> area_index(config, area) end)
    |> Enum.map(fn {area, resources} ->
      %{
        title: area_title(area),
        area: area,
        domain: if(domain?(area), do: area),
        items: Enum.map(resources, &item(config, &1))
      }
    end)
  end

  @doc "Returns `%{label, path}` for every layer of a stack."
  @spec breadcrumbs([Layer.t()]) :: [%{label: String.t(), path: String.t()}]
  def breadcrumbs(layers) do
    Enum.map(layers, &%{label: crumb_label(&1), path: &1.path})
  end

  @doc "Returns the display label of a resource's collection."
  @spec collection_label(map, module) :: String.t()
  def collection_label(config, resource) do
    ui = Map.get(config.ui, resource, resource)

    with nil <- Routes.screen(config, resource, :title) do
      case Declaration.get(Declaration.for_module(ui), :views, :index) do
        %{title: title} when is_binary(title) -> title
        _ -> Derive.pluralize(Derive.resource_name(resource))
      end
    end
  end

  @doc "Returns the menu area of a resource: its `screens:` area, else its domain."
  @spec area(map, module) :: term
  def area(config, resource),
    do: Routes.screen(config, resource, :area) || Ash.Resource.Info.domain(resource)

  defp item(config, resource) do
    %{
      resource: resource,
      key: Routes.key(config, resource),
      label: collection_label(config, resource),
      path: Routes.collection_path(config, resource)
    }
  end

  defp crumb_label(%Layer{title: title}) when is_binary(title) and title != "", do: title
  defp crumb_label(%Layer{kind: :component, path: path}), do: path

  defp crumb_label(%Layer{resource: resource, mode: mode, id: id}) when mode in [:show, :edit],
    do: "#{Derive.resource_name(resource)} #{id}" |> String.trim()

  defp crumb_label(%Layer{resource: resource}),
    do: Derive.pluralize(Derive.resource_name(resource))

  defp area_title(nil), do: "Resources"
  defp area_title(area) when is_binary(area), do: area

  defp area_title(area) when is_atom(area) do
    if domain?(area), do: domain_title(area), else: area |> to_string() |> Derive.humanize()
  end

  defp domain?(area) when is_atom(area) and not is_nil(area) do
    match?({:module, _}, Code.ensure_compiled(area)) and Spark.Dsl.is?(area, Ash.Domain)
  rescue
    _ -> false
  end

  defp domain?(_area), do: false

  defp domain_title(domain) do
    description =
      try do
        Spark.Dsl.Extension.get_opt(domain, [:domain], :description, nil)
      rescue
        _ -> nil
      end

    if is_binary(description) and description != "" do
      description
    else
      domain |> Module.split() |> List.last() |> Macro.underscore() |> Derive.humanize()
    end
  end

  # Domain areas in source order; other areas after them, in first-seen order of the served
  # resources.
  defp area_index(config, area) do
    case Enum.find_index(config.sources, &(&1 == area)) do
      nil ->
        resources = Routes.served_resources(config)
        index = Enum.find_index(resources, &(area(config, &1) == area)) || 0
        length(config.sources) + index

      index ->
        index
    end
  end

  defp readable?(resource, context) do
    if Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(resource) do
      case Derive.action_of_type(resource, :read) do
        nil ->
          false

        read ->
          Ash.can?({resource, read.name}, Map.get(context, :actor),
            tenant: Map.get(context, :tenant),
            maybe_is: false
          )
      end
    else
      true
    end
  rescue
    _ -> false
  end
end
