defmodule AshSDUI.Shell.Navigation do
  @moduledoc """
  Menu and breadcrumbs derived from the routes config (FR-DS-21).

  There is no navigation registry: a domain is a section, a served resource is
  an item in domain order, and an item whose read action the actor cannot run
  (resources with `Ash.Policy.Authorizer`) is hidden.
  """

  alias AshSDUI.Declaration
  alias AshSDUI.Declaration.Derive
  alias AshSDUI.Routes
  alias AshSDUI.Shell.Layer

  require Spark.Dsl.Extension

  @type item :: %{resource: module, label: String.t(), path: String.t()}
  @type section :: %{title: String.t(), domain: module | nil, items: [item]}

  @doc "Returns menu sections for `config`, filtered for the actor in `context`."
  @spec menu(map, map) :: [section]
  def menu(config, context), do: sections(config, &readable?(&1, context))

  @doc "Returns every section of `config` with every served resource, unfiltered."
  @spec sections(map, (module -> boolean)) :: [section]
  def sections(config, keep? \\ fn _resource -> true end) do
    config
    |> Routes.served_resources()
    |> Enum.filter(keep?)
    |> Enum.group_by(&Ash.Resource.Info.domain/1)
    |> Enum.sort_by(fn {domain, _} -> domain_index(config, domain) end)
    |> Enum.map(fn {domain, resources} ->
      %{
        title: domain_title(domain),
        domain: domain,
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

    case Declaration.get(Declaration.for_module(ui), :views, :index) do
      %{title: title} when is_binary(title) -> title
      _ -> Derive.pluralize(Derive.resource_name(resource))
    end
  end

  defp item(config, resource) do
    %{
      resource: resource,
      label: collection_label(config, resource),
      path: Routes.join(config.base, Routes.slug(resource))
    }
  end

  defp crumb_label(%Layer{title: title}) when is_binary(title) and title != "", do: title
  defp crumb_label(%Layer{kind: :component, path: path}), do: path

  defp crumb_label(%Layer{resource: resource, mode: mode, id: id}) when mode in [:show, :edit],
    do: "#{Derive.resource_name(resource)} #{id}" |> String.trim()

  defp crumb_label(%Layer{resource: resource}),
    do: Derive.pluralize(Derive.resource_name(resource))

  defp domain_title(nil), do: "Resources"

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

  defp domain_index(config, domain) do
    Enum.find_index(config.sources, &(&1 == domain)) || length(config.sources)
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
