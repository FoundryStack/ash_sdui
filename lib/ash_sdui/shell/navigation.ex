defmodule AshSDUI.Shell.Navigation do
  @moduledoc """
  Menu and breadcrumbs derived from the routes config (FR-DS-21).

  There is no navigation registry: an area is a section, a served resource is
  an item in area order, and an item whose read action the actor cannot run
  (resources with `Ash.Policy.Authorizer`) is hidden. A resource's area is its
  domain unless `screens:` names another; its label is the `screens:` title, else
  the index view title, else the plural resource name.

  Areas are data too (`areas:` and `area_state:` of `ash_sdui_routes/2`): their order,
  title and description, and a state per actor - shown, hidden or locked with a note.
  """

  alias AshSDUI.Declaration
  alias AshSDUI.Declaration.Derive
  alias AshSDUI.I18n
  alias AshSDUI.Routes
  alias AshSDUI.Shell.Layer

  @type item :: %{resource: module, key: String.t(), label: String.t(), path: String.t()}
  @type state :: :ok | :hidden | {:locked, String.t()}
  @type section :: %{
          title: String.t(),
          area: term,
          key: String.t(),
          path: String.t(),
          description: String.t() | nil,
          domain: module | nil,
          state: :ok | {:locked, String.t()},
          items: [item]
        }

  @doc """
  Returns menu sections for `config`, filtered for the actor in `context`: unreadable items
  are dropped, `:area_state` hides areas or locks them (a locked section has no items).
  """
  @spec menu(map, map) :: [section]
  def menu(config, context) do
    config
    |> sections(&readable?(&1, context))
    |> Enum.flat_map(fn section ->
      case area_state(config, section.area, context) do
        :ok -> [section]
        :hidden -> []
        {:locked, _note} = locked -> [%{section | state: locked, items: []}]
      end
    end)
  end

  @doc """
  Returns every section of `config`: areas listed in `areas:` (even without screens), then
  the areas of the served resources that `keep?` keeps, unfiltered by `:area_state`.
  """
  @spec sections(map, (module -> boolean)) :: [section]
  def sections(config, keep? \\ fn _resource -> true end) do
    grouped =
      config
      |> Routes.served_resources()
      |> Enum.filter(keep?)
      |> Enum.group_by(&area(config, &1))

    config
    |> areas()
    |> Enum.filter(&(declared?(config, &1) or Map.has_key?(grouped, &1)))
    |> Enum.map(&section(config, &1, Map.get(grouped, &1, [])))
  end

  @doc "Returns every area of `config` in menu order: listed areas, then derived ones."
  @spec areas(map) :: [term]
  def areas(config) do
    derived =
      config
      |> Routes.served_resources()
      |> Enum.map(&area(config, &1))
      |> Enum.uniq()
      |> Enum.sort_by(&area_index(config, &1))

    Enum.uniq(Enum.map(Map.get(config, :areas, []), &elem(&1, 0)) ++ derived)
  end

  @doc "Finds the area whose key is `key`."
  @spec find_area(map, String.t()) :: {:ok, term} | :error
  def find_area(config, key) do
    case Enum.find(areas(config), &(area_key(&1) == key)) do
      nil -> :error
      area -> {:ok, area}
    end
  end

  @doc "Returns the URL key of an area: a domain's underscored name, an atom or a string."
  @spec area_key(term) :: String.t()
  def area_key(area) when is_binary(area), do: area

  def area_key(area) when is_atom(area) and not is_nil(area) do
    if domain?(area),
      do: area |> Module.split() |> List.last() |> Macro.underscore(),
      else: Atom.to_string(area)
  end

  def area_key(_area), do: "resources"

  @doc "Returns the path of an area's page: `/BASE/_area/KEY`."
  @spec area_path(map, term) :: String.t()
  def area_path(config, area), do: Routes.join(config.base, "_area/" <> area_key(area))

  @doc "Returns the title of an area: its `areas:` title, a domain's description or name."
  @spec area_title(map, term) :: String.t()
  def area_title(config, area), do: I18n.app(area_meta(config, area, :title)) || area_title(area)

  @doc """
  Returns the state of an area for `context` from the `:area_state` function: `:ok`,
  `:hidden` or `{:locked, note}`. Without the option every area is `:ok`.
  """
  @spec area_state(map, term, map) :: state
  def area_state(config, area, context) do
    case Map.get(config, :area_state) do
      {module, function} ->
        case apply(module, function, [area, context]) do
          {:locked, note} -> {:locked, to_string(note)}
          :hidden -> :hidden
          _ok -> :ok
        end

      nil ->
        :ok
    end
  end

  defp section(config, area, resources) do
    %{
      title: area_title(config, area),
      area: area,
      key: area_key(area),
      path: area_path(config, area),
      description: I18n.app(area_meta(config, area, :description)),
      domain: if(domain?(area), do: area),
      state: :ok,
      items: Enum.map(resources, &item(config, &1))
    }
  end

  defp declared?(config, area),
    do: Enum.any?(Map.get(config, :areas, []), &(elem(&1, 0) == area))

  defp area_meta(config, area, key) do
    case List.keyfind(Map.get(config, :areas, []), area, 0) do
      {_area, meta} -> Map.get(meta, key)
      nil -> nil
    end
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

    with nil <- I18n.app(Routes.screen(config, resource, :title)) do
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

  defp area_title(nil), do: I18n.t("Resources")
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

  # Derived areas: domains in source order, other areas after them in first-seen order of the
  # served resources.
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
