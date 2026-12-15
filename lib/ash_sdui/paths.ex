defmodule AshSDUI.Paths do
  @moduledoc """
  Compile-checked path helpers derived from the router's `ash_sdui_routes`
  calls (FR-DS-20).

      defmodule MyAppWeb.Screens do
        use AshSDUI.Paths, router: MyAppWeb.Router
      end

      MyAppWeb.Screens.orders_path()                 #=> "/admin/orders"
      MyAppWeb.Screens.orders_path(filters: %{state: :pending})
      MyAppWeb.Screens.order_path(order)             #=> "/admin/orders/ID"
      MyAppWeb.Screens.new_order_path()              #=> "/admin/orders/new"
      MyAppWeb.Screens.edit_order_path(order)        #=> "/admin/orders/ID/edit"
      MyAppWeb.Screens.order_lines_path(order)       #=> "/admin/orders/ID/lines"

  Helpers exist only for what is served: no `new_` helper without a create
  action, no `edit_` helper without an update action, and child helpers only
  for to-many relationships to served resources. Calling a helper that does
  not exist is an undefined-function warning at compile time, so a removed
  screen breaks the build instead of a link. The module recompiles when the
  router does.
  """

  alias AshSDUI.Declaration.Derive
  alias AshSDUI.Routes

  defmacro __using__(opts) do
    router = opts |> Keyword.fetch!(:router) |> Macro.expand(__CALLER__)

    quote bind_quoted: [router: router] do
      helpers = AshSDUI.Paths.helpers(router)

      for {name, :collection, path, _note} <- helpers do
        @doc "`#{path}`"
        def unquote(name)(query \\ []), do: AshSDUI.Paths.with_query(unquote(path), query)
      end

      for {name, kind, path, _note} <- helpers, kind in [:record, :child] do
        @doc "`#{path}`"
        def unquote(name)(record_or_id, query \\ []),
          do: AshSDUI.Paths.with_query(AshSDUI.Paths.put_id(unquote(path), record_or_id), query)
      end
    end
  end

  @doc "Returns the shell route configs of a router."
  @spec configs(module) :: [map]
  def configs(router) do
    Code.ensure_compiled!(router)

    router.__routes__()
    |> Enum.flat_map(fn route ->
      case route.metadata do
        %{phoenix_live_view: {live_view, _action, _opts, _extra}} ->
          if shell?(live_view), do: [live_view.__ash_sdui_routes__()], else: []

        _ ->
          []
      end
    end)
    |> Enum.uniq()
  end

  # `Code.ensure_compiled/1`, not `ensure_loaded?/1`: this also runs at compile
  # time, when the router's shell module may not be loaded yet.
  defp shell?(live_view) do
    match?({:module, _}, Code.ensure_compiled(live_view)) and
      function_exported?(live_view, :__ash_sdui_routes__, 0)
  end

  @doc false
  # `{function_name, kind, path_pattern, note}` for every helper of a router.
  def helpers(router) do
    router
    |> configs()
    |> Enum.flat_map(fn config ->
      refuse_conflicts!(config)
      served = Routes.served_resources(config)
      Enum.flat_map(served, &resource_helpers(config, served, &1))
    end)
    |> Enum.uniq_by(fn {name, _kind, _path, _extra} -> name end)
  end

  defp refuse_conflicts!(config) do
    case Routes.conflicts(config) do
      [] ->
        :ok

      conflicts ->
        raise ArgumentError,
              "ash_sdui_routes under #{inspect(config.base)}: " <> describe_conflicts(conflicts)
    end
  end

  @doc false
  def describe_conflicts(conflicts) do
    Enum.map_join(conflicts, "; ", fn {kind, value, resources} ->
      "screen #{kind} #{inspect(value)} is claimed by #{Enum.map_join(resources, ", ", &inspect/1)}"
    end)
  end

  defp resource_helpers(config, served, resource) do
    singular = Derive.singular(resource)
    collection = Routes.collection_path(config, resource)
    record = collection <> "/:id"

    [
      {:"#{Routes.slug(resource)}_path", :collection, collection, nil},
      Derive.action_of_type(resource, :read) && {:"#{singular}_path", :record, record, nil},
      Derive.action_of_type(resource, :create) &&
        {:"new_#{singular}_path", :collection, collection <> "/new", nil},
      Derive.action_of_type(resource, :update) &&
        {:"edit_#{singular}_path", :record, record <> "/edit", nil}
    ]
    |> Enum.reject(&(&1 in [nil, false]))
    |> Kernel.++(
      resource
      |> Ash.Resource.Info.public_relationships()
      |> Enum.filter(&(&1.type == :has_many and &1.destination in served))
      |> Enum.map(fn relationship ->
        {:"#{singular}_#{relationship.name}_path", :child, record <> "/#{relationship.name}",
         inspect(relationship.destination)}
      end)
    )
  end

  @doc false
  def put_id(path, %{id: id}), do: put_id(path, id)
  def put_id(path, id), do: String.replace(path, ":id", to_string(id))

  @doc false
  def with_query(path, query) when query in [[], %{}, nil], do: path
  def with_query(path, query), do: path <> "?" <> Plug.Conn.Query.encode(query)
end
