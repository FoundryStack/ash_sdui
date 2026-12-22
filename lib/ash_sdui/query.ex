defmodule AshSDUI.Query do
  @moduledoc """
  Generic query-state model used by views and bindings.

  The struct captures the user-controlled parts of collection state in a runtime
  friendly way, while the query schema provides the allowed search, filter, and
  sort fields.

  A `limit` from params is capped at `config :ash_sdui, :max_query_limit`
  (default 100).

  A tree (`put_tree/2`, from `view :index, tree: [parent: :parent_id]`) reads the
  roots and the children of the expanded rows (`expanded` param, comma-separated
  ids) while the list is not searched or filtered; a search or filter reads flat.

  A schema with `archived: [read_action: action, field: :archived_at]` shows records
  marked for deletion on `archived=true`: the list reads through `read_action`, and
  `archived?/2` tells a muted row.

  A list whose read action pages by key (`put_keyset/3`: the action allows keyset and either
  not offset or `config :ash, :default_page_type, :keyset`) reads the page after the `after`
  cursor (`next_cursor/2`), so rows inserted meanwhile neither repeat nor skip. A sort by an
  aggregate or a calculation pages by offset (FR-DS-51).

  A schema with `totals: [amount: :sum]` gives the list a totals row: `totals/3` aggregates the
  filtered rows in the data layer, whatever the page (FR-DS-53).

  A schema with `search_action: {:search, :query}` (or `search_action: :search`, argument
  `:query`) searches through that read action (FR-DS-55): a typed string reads the list through
  the action with the string as its argument, in the action's order and under its own limit, the
  filters still applied; the `search` fields' `contains` filter is not used. An empty string
  reads as before.
  """

  alias AshSDUI.Runtime.Normalize

  defstruct [
    :name,
    search_fields: [],
    search_action: nil,
    filter_fields: [],
    sort_fields: [],
    default_sort: nil,
    default_limit: nil,
    params: %{},
    search: nil,
    filters: %{},
    sort: [],
    limit: nil,
    offset: nil,
    after: nil,
    keyset: nil,
    totals: [],
    source: nil,
    tree: nil,
    expanded: [],
    archived: nil,
    show_archived?: false,
    scope: []
  ]

  @type sort_direction :: :asc | :desc
  @type sort_entry :: atom | {atom, sort_direction}

  @type t :: %__MODULE__{
          name: atom | nil,
          search_fields: [atom],
          search_action: {atom, atom} | nil,
          filter_fields: [atom],
          sort_fields: [atom],
          default_sort: sort_entry | [sort_entry] | nil,
          default_limit: pos_integer | nil,
          params: map,
          search: String.t() | nil,
          filters: map,
          sort: [sort_entry],
          limit: pos_integer | nil,
          offset: non_neg_integer | nil,
          after: String.t() | nil,
          keyset: [atom] | nil,
          totals: keyword,
          source: term,
          tree: %{parent: atom, expanded: :roots | :all} | nil,
          expanded: [String.t()],
          archived: %{read_action: atom, field: atom, toggle: boolean} | nil,
          show_archived?: boolean,
          scope: keyword
        }

  @doc "Builds a runtime query from params and a declared schema."
  @spec from_params(map | keyword | nil, struct | map | nil) :: t | nil
  def from_params(_params, nil), do: nil

  def from_params(params, schema) do
    params = Normalize.mapify(params)
    archived = normalize_archived(Map.get(schema, :archived))

    %__MODULE__{
      name: Map.get(schema, :name),
      archived: archived,
      show_archived?:
        not is_nil(archived) and
          (Map.get(params, "archived") || Map.get(params, :archived)) in ["true", true],
      search_fields: normalize_atom_list(Map.get(schema, :search, [])),
      search_action: normalize_search_action(Map.get(schema, :search_action)),
      filter_fields: normalize_atom_list(Map.get(schema, :filters, [])),
      sort_fields: normalize_atom_list(Map.get(schema, :sort, [])),
      default_sort: Map.get(schema, :default_sort),
      default_limit: Map.get(schema, :default_limit),
      params: params,
      search: normalize_search(Map.get(params, "search") || Map.get(params, :search)),
      filters: normalize_filters(params, schema),
      sort:
        params
        |> Map.get("sort", Map.get(params, :sort))
        |> normalize_sort(Map.get(schema, :sort, []), Map.get(schema, :default_sort)),
      limit:
        (Map.get(params, "limit") || Map.get(params, :limit))
        |> normalize_integer(Map.get(schema, :default_limit))
        |> cap_limit(),
      offset: normalize_integer(Map.get(params, "offset") || Map.get(params, :offset), nil),
      after: normalize_search(Map.get(params, "after") || Map.get(params, :after)),
      totals: Map.get(schema, :totals) || [],
      expanded: normalize_ids(Map.get(params, "expanded") || Map.get(params, :expanded)),
      source: schema
    }
  end

  @doc "Updates a query from a named event and params."
  @spec update(t | nil, atom, map | keyword | nil) :: t | nil
  def update(nil, _event, _params), do: nil

  def update(%__MODULE__{} = query, :reset, _params) do
    keep_scope(from_params(%{}, query_schema(query)), query)
  end

  def update(%__MODULE__{} = query, event, params)
      when event in [:params, :search, :filter, :sort, :paginate] do
    merged =
      query.params
      |> Map.merge(Normalize.mapify(params))
      |> maybe_reset_offset(event)

    keep_scope(from_params(merged, query_schema(query)), query)
  end

  @doc "Returns `query` with a fixed scope filter, building a bare query when there is none."
  @spec put_scope(t | nil, keyword) :: t | nil
  def put_scope(query, scope) when scope in [nil, []], do: query
  def put_scope(nil, scope), do: %__MODULE__{scope: scope}
  def put_scope(%__MODULE__{} = query, scope), do: %{query | scope: scope}

  defp keep_scope(%__MODULE__{} = updated, %__MODULE__{} = query),
    do: %{updated | scope: query.scope, tree: query.tree, keyset: query.keyset}

  defp keep_scope(updated, _query), do: updated

  @doc """
  Makes the list a tree by `parent` (`[parent: attr, expanded: :roots | :all]`), building a
  bare query from `params` when there is none. `nil` leaves the query as it is.
  """
  @spec put_tree(t | nil, keyword | nil, map) :: t | nil
  def put_tree(query, tree, params \\ %{})
  def put_tree(query, nil, _params), do: query

  def put_tree(nil, tree, params) do
    params = Normalize.mapify(params)
    query = %__MODULE__{params: params, expanded: normalize_ids(Map.get(params, "expanded"))}
    put_tree(query, tree, params)
  end

  def put_tree(%__MODULE__{} = query, tree, _params) do
    parent = Keyword.fetch!(tree, :parent)
    %{query | tree: %{parent: parent, expanded: Keyword.get(tree, :expanded, :roots)}}
  end

  @doc """
  Pages the list by key when `action` of `resource` does (see the moduledoc): remembers the
  attributes a keyset may sort by and takes the action's default page size.
  """
  @spec put_keyset(t | nil, module, atom | nil) :: t | nil
  def put_keyset(%__MODULE__{} = query, resource, action) do
    case action && Ash.Resource.Info.action(resource, action) do
      %{pagination: %{keyset?: true} = pagination} ->
        if pagination.offset? and Application.get_env(:ash, :default_page_type) != :keyset do
          query
        else
          attributes = Enum.map(Ash.Resource.Info.attributes(resource), & &1.name)
          %{query | keyset: attributes, limit: query.limit || pagination.default_limit}
        end

      _other ->
        query
    end
  end

  def put_keyset(query, _resource, _action), do: query

  @doc "True when the list pages by key: a keyset read sorted by attributes only."
  @spec keyset?(t | nil) :: boolean
  def keyset?(%__MODULE__{keyset: [_ | _] = attributes, sort: sort}),
    do: Enum.all?(sort, &(sort_field(&1) in attributes))

  def keyset?(_query), do: false

  @doc """
  True when a list that pages by key pages by offset instead, because it is sorted by an
  aggregate or a calculation (FR-DS-51): the screen says so beside its pager.
  """
  @spec offset_paged?(t | nil) :: boolean
  def offset_paged?(%__MODULE__{keyset: [_ | _]} = query), do: not keyset?(query)
  def offset_paged?(_query), do: false

  defp sort_field({field, _dir}), do: field
  defp sort_field(field), do: field

  @doc "The cursor of the page after `records`, or nil when the page is not full."
  @spec next_cursor(t | nil, [struct]) :: String.t() | nil
  def next_cursor(%__MODULE__{limit: limit} = query, records) when is_integer(limit) do
    if keyset?(query) and length(records) >= limit,
      do: records |> List.last() |> Map.get(:__metadata__, %{}) |> Map.get(:keyset)
  end

  def next_cursor(_query, _records), do: nil

  @doc """
  The values of the totals row: each `totals` aggregate over the rows the list's scope, search
  and filters match, in one `Ash.aggregate/3` call; `%{}` without totals.
  """
  @spec totals(t | nil, module, keyword) :: map
  def totals(%__MODULE__{totals: [_ | _] = totals} = query, resource, opts) do
    aggregates = for {field, kind} <- totals, do: {field, kind, field: field}
    filter = ash_filter(query)

    resource
    |> Ash.Query.new()
    |> then(&if(filter, do: Ash.Query.do_filter(&1, filter), else: &1))
    |> then(
      &Enum.reduce(arguments(query), &1, fn {k, v}, q -> Ash.Query.set_argument(q, k, v) end)
    )
    |> Ash.aggregate(aggregates, opts)
    |> case do
      {:ok, values} -> values
      {:error, _reason} -> %{}
    end
  end

  def totals(_query, _resource, _opts), do: %{}

  @doc "True when the list reads level by level: a `:roots` tree, not searched or filtered."
  @spec by_level?(t | nil) :: boolean
  def by_level?(%__MODULE__{tree: %{expanded: :roots}} = query),
    do: query.search in [nil, ""] and map_size(query.filters) == 0

  def by_level?(_query), do: false

  @doc "Returns the query with row `id` expanded or collapsed."
  @spec toggle_expanded(t, String.t()) :: t
  def toggle_expanded(%__MODULE__{expanded: expanded} = query, id) do
    expanded = if id in expanded, do: List.delete(expanded, id), else: expanded ++ [id]

    %{
      query
      | expanded: expanded,
        params: Map.put(query.params, "expanded", Enum.join(expanded, ","))
    }
  end

  @doc """
  The `sort` param that sorts the list by `field` next: descending when the list already sorts
  by it ascending, else ascending. `requested` (`"asc"` or `"desc"`) wins.
  """
  @spec next_sort(t, atom | String.t(), String.t() | nil) :: String.t()
  def next_sort(%__MODULE__{sort: sort}, field, requested \\ nil) do
    name = to_string(field)

    descending? =
      case requested do
        "desc" -> true
        "asc" -> false
        _other -> Enum.any?(sort, &ascending?(&1, name))
      end

    if descending?, do: "-" <> name, else: name
  end

  defp ascending?({field, :asc}, name), do: to_string(field) == name
  defp ascending?(field, name) when is_atom(field), do: to_string(field) == name
  defp ascending?(_entry, _name), do: false

  @doc "Returns the query with archived records shown or hidden."
  @spec toggle_archived(t) :: t
  def toggle_archived(%__MODULE__{archived: nil} = query), do: query

  def toggle_archived(%__MODULE__{} = query) do
    show? = not query.show_archived?
    %{query | show_archived?: show?, params: Map.put(query.params, "archived", to_string(show?))}
  end

  @doc """
  The read action of a list: the search action while a string is searched through one
  (FR-DS-55), else the archived read while archived records are shown.
  """
  @spec read_action(t | nil, atom | nil) :: atom | nil
  def read_action(%__MODULE__{search_action: {action, _argument}, search: search}, _action)
      when is_binary(search),
      do: action

  def read_action(%__MODULE__{show_archived?: true, archived: %{read_action: action}}, _action),
    do: action

  def read_action(_query, action), do: action

  @doc "True when `record` is marked for deletion under the query's `archived` schema."
  @spec archived?(t | nil, map) :: boolean
  def archived?(%__MODULE__{archived: %{field: field}}, record),
    do: not is_nil(Map.get(record, field))

  def archived?(_query, _record), do: false

  @doc "The read action's arguments: the searched string under the search action's argument."
  @spec arguments(t | nil) :: map
  def arguments(%__MODULE__{search_action: {_action, argument}, search: search})
      when is_binary(search),
      do: %{argument => search}

  def arguments(_query), do: %{}

  @doc "True when the list has a search box: search fields or a search action."
  @spec searchable?(t | nil) :: boolean
  def searchable?(%__MODULE__{search_action: {_action, _argument}}), do: true
  def searchable?(%__MODULE__{search_fields: [_ | _]}), do: true
  def searchable?(_query), do: false

  defp action_search?(%__MODULE__{search_action: {_action, _argument}, search: search}),
    do: is_binary(search)

  defp action_search?(_query), do: false

  @doc "Converts query state into Ash read options."
  @spec to_ash_opts(t | nil, keyword) :: keyword
  def to_ash_opts(query, opts \\ [])
  def to_ash_opts(nil, opts), do: opts

  def to_ash_opts(%__MODULE__{} = query, opts) do
    opts
    |> Normalize.maybe_put_keyword(:filter, ash_filter(query))
    |> Normalize.maybe_put_keyword(:sort, ash_sort(query))
    |> Normalize.maybe_put_keyword(:page, ash_page(query))
  end

  @doc "Serializes a runtime query back into URL params."
  @spec to_params(t | nil) :: map
  def to_params(nil), do: %{}

  def to_params(%__MODULE__{} = query) do
    %{}
    |> Normalize.maybe_put_map("search", query.search)
    |> Normalize.maybe_put_map("limit", query.limit)
    |> Normalize.maybe_put_map("offset", query.offset)
    |> Normalize.maybe_put_map("after", query.after)
    |> Normalize.maybe_put_map("sort", sort_query_param(query.sort))
    |> Normalize.maybe_put_map("filters", stringify_keys(query.filters))
    |> Normalize.maybe_put_map("expanded", expanded_param(query.expanded))
    |> Normalize.maybe_put_map("archived", if(query.show_archived?, do: "true"))
  end

  defp expanded_param([]), do: nil
  defp expanded_param(ids), do: Enum.join(ids, ",")

  @doc "Merges query params into a path while preserving unrelated params."
  @spec merge_path(String.t(), t | nil, map | nil) :: String.t()
  def merge_path(path, query, current_params \\ %{})

  def merge_path(path, nil, _current_params), do: path

  def merge_path(path, %__MODULE__{} = query, current_params) do
    params =
      current_params
      |> normalize_params()
      |> Map.merge(to_params(query))
      |> Enum.reject(fn {_key, value} -> blank_query_value?(value) end)
      |> Enum.flat_map(fn {key, value} ->
        flatten_query_param(to_string(key), value)
      end)
      |> Enum.sort_by(&elem(&1, 0))

    case URI.encode_query(params) do
      "" -> path
      encoded -> path <> "?" <> encoded
    end
  end

  defp query_schema(query) do
    %{
      name: query.name,
      search: query.search_fields,
      search_action: query.search_action,
      filters: query.filter_fields,
      sort: query.sort_fields,
      default_sort: query.default_sort,
      default_limit: query.default_limit,
      archived: query.archived,
      totals: query.totals
    }
  end

  # `scope` is a fixed filter set by the caller (for example a parent layer's
  # relationship keys). It is not user input and is never dropped.
  defp ash_filter(%__MODULE__{} = query) do
    (query.scope || [])
    |> Enum.concat(level_filter(query))
    |> maybe_add_search(query.search, if(query.search_action, do: [], else: query.search_fields))
    |> Enum.concat(
      Enum.flat_map(query.filters, fn {field, value} ->
        filter_clause(field, value)
      end)
    )
    |> case do
      [] -> nil
      filters -> filters
    end
  end

  defp level_filter(query) do
    if by_level?(query) do
      parent = query.tree.parent

      case query.expanded do
        [] -> [{parent, [is_nil: true]}]
        ids -> [[or: [[{parent, [is_nil: true]}], [{parent, [in: ids]}]]]]
      end
    else
      []
    end
  end

  defp normalize_archived(nil), do: nil
  defp normalize_archived(%{read_action: _} = archived), do: archived

  defp normalize_archived(archived) when is_list(archived) do
    %{
      read_action: Keyword.fetch!(archived, :read_action),
      field: Keyword.get(archived, :field, :archived_at),
      toggle: Keyword.get(archived, :toggle, true)
    }
  end

  defp normalize_ids(nil), do: []
  defp normalize_ids(ids) when is_binary(ids), do: String.split(ids, ",", trim: true)
  defp normalize_ids(ids) when is_list(ids), do: Enum.map(ids, &to_string/1)
  defp normalize_ids(_ids), do: []

  defp maybe_add_search(filters, nil, _fields), do: filters
  defp maybe_add_search(filters, "", _fields), do: filters
  defp maybe_add_search(filters, _search, []), do: filters

  defp maybe_add_search(filters, search, fields) do
    keyword_filters =
      Enum.map(fields, fn field ->
        {field, [contains: search]}
      end)

    [[or: keyword_filters] | filters]
  end

  defp ash_sort(%__MODULE__{sort: []}), do: nil
  defp ash_sort(%__MODULE__{} = query), do: unless(action_search?(query), do: query.sort)

  defp ash_page(%__MODULE__{limit: nil, offset: nil}), do: nil

  defp ash_page(%__MODULE__{} = query) do
    cond do
      action_search?(query) -> nil
      keyset?(query) -> Normalize.maybe_put_keyword([limit: query.limit], :after, query.after)
      true -> offset_page(query)
    end
  end

  defp normalize_search_action(nil), do: nil
  defp normalize_search_action(action) when is_atom(action), do: {action, :query}

  defp normalize_search_action({action, argument}) when is_atom(action) and is_atom(argument),
    do: {action, argument}

  defp offset_page(query) do
    []
    |> Normalize.maybe_put_keyword(:limit, query.limit)
    |> Normalize.maybe_put_keyword(:offset, query.offset)
  end

  defp normalize_filters(params, schema) do
    declared = normalize_atom_list(Map.get(schema, :filters, []))
    raw = Map.get(params, "filters") || Map.get(params, :filters) || %{}
    raw = Normalize.mapify(raw)

    declared
    |> Enum.reduce(%{}, fn field, acc ->
      string_key = Atom.to_string(field)

      value =
        Map.get(raw, string_key) ||
          Map.get(raw, field) ||
          flattened_filter_value(params, string_key)

      if blank_filter_value?(value) do
        acc
      else
        Map.put(acc, field, normalize_filter_value(value))
      end
    end)
  end

  defp normalize_sort(nil, _allowed, default_sort), do: List.wrap(default_sort)
  defp normalize_sort("", _allowed, default_sort), do: List.wrap(default_sort)

  defp normalize_sort(sort, allowed, _default_sort) do
    allowed =
      allowed
      |> normalize_atom_list()
      |> Enum.map(&{Atom.to_string(&1), &1})
      |> Map.new()

    sort
    |> List.wrap()
    |> Enum.flat_map(&split_sort_input/1)
    |> Enum.map(&parse_sort_entry(&1, allowed))
    |> Enum.filter(fn
      {field, _dir} -> Map.has_key?(allowed, Atom.to_string(field))
      field when is_atom(field) -> Map.has_key?(allowed, Atom.to_string(field))
      _ -> false
    end)
  end

  defp split_sort_input(sort) when is_binary(sort), do: String.split(sort, ",", trim: true)
  defp split_sort_input(sort), do: [sort]

  defp parse_sort_entry("-" <> field, allowed), do: {Map.get(allowed, field), :desc}

  defp parse_sort_entry("+" <> field, allowed), do: {Map.get(allowed, field), :asc}

  defp parse_sort_entry(field, allowed) when is_binary(field), do: Map.get(allowed, field)
  defp parse_sort_entry({field, dir}, _allowed) when dir in [:asc, :desc], do: {field, dir}
  defp parse_sort_entry(field, _allowed) when is_atom(field), do: field
  defp parse_sort_entry(other, _allowed), do: other

  defp normalize_search(search) when is_binary(search) do
    search = String.trim(search)
    if search == "", do: nil, else: search
  end

  defp normalize_search(_search), do: nil

  defp normalize_integer(nil, default), do: default
  defp normalize_integer("", default), do: default

  defp normalize_integer(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {int, ""} when int >= 0 -> int
      _ -> default
    end
  end

  defp normalize_integer(value, _default) when is_integer(value) and value >= 0, do: value
  defp normalize_integer(_value, default), do: default

  defp cap_limit(nil), do: nil
  defp cap_limit(limit), do: min(limit, Application.get_env(:ash_sdui, :max_query_limit, 100))

  defp normalize_atom_list(list) do
    list
    |> List.wrap()
    |> Enum.filter(&is_atom/1)
  end

  defp normalize_filter_value(value) when is_map(value) do
    value
    |> Normalize.mapify()
    |> Enum.reduce(%{}, fn {key, subvalue}, acc ->
      if blank?(subvalue) do
        acc
      else
        Map.put(acc, to_string(key), subvalue)
      end
    end)
  end

  defp normalize_filter_value(value), do: value

  defp filter_clause(_field, value) when value == nil, do: []

  defp filter_clause(field, value) when is_map(value) do
    case range_filter(value) do
      [] -> []
      range -> [{field, range}]
    end
  end

  defp filter_clause(field, value), do: [{field, value}]

  defp range_filter(value) do
    []
    |> maybe_put_range(:gte, Map.get(value, "from"), :from)
    |> maybe_put_range(range_operator(Map.get(value, "to")), Map.get(value, "to"), :to)
  end

  defp maybe_put_range(acc, _op, nil, _bound), do: acc
  defp maybe_put_range(acc, _op, "", _bound), do: acc

  defp maybe_put_range(acc, op, value, bound) do
    case parse_range_bound(value, bound) do
      nil -> acc
      parsed -> Keyword.put(acc, op, parsed)
    end
  end

  defp parse_range_bound(value, :from) do
    parse_range_datetime(value, :from)
  end

  defp parse_range_bound(value, :to) do
    parse_range_datetime(value, :to)
  end

  defp parse_range_datetime(value, bound) do
    value = to_string(value)

    cond do
      String.contains?(value, "T") ->
        with {:ok, naive} <- NaiveDateTime.from_iso8601(normalize_datetime_local(value)),
             {:ok, datetime} <- DateTime.from_naive(naive, "Etc/UTC") do
          datetime
        else
          _ -> nil
        end

      bound == :from ->
        with {:ok, date} <- Date.from_iso8601(value),
             {:ok, datetime} <- DateTime.new(date, ~T[00:00:00], "Etc/UTC") do
          datetime
        else
          _ -> nil
        end

      true ->
        with {:ok, date} <- Date.from_iso8601(value),
             next_date <- Date.add(date, 1),
             {:ok, datetime} <- DateTime.new(next_date, ~T[00:00:00], "Etc/UTC") do
          datetime
        else
          _ -> nil
        end
    end
  end

  defp normalize_datetime_local(value) do
    case String.split(value, "T", parts: 2) do
      [date, time] ->
        time =
          case String.split(time, ":") do
            [hour, minute] -> "#{hour}:#{minute}:00"
            [hour, minute, second] -> "#{hour}:#{minute}:#{second}"
            other -> Enum.join(other, ":")
          end

        "#{date}T#{time}"

      _ ->
        value
    end
  end

  defp range_operator(value) when is_binary(value) do
    if String.contains?(value, "T"), do: :lte, else: :lt
  end

  defp range_operator(_value), do: :lt

  defp blank_filter_value?(value) when is_map(value) do
    value
    |> Normalize.mapify()
    |> Enum.all?(fn {_key, subvalue} -> blank?(subvalue) end)
  end

  defp blank_filter_value?(value), do: blank?(value)

  defp flattened_filter_value(params, field_name) do
    prefix = "filters[#{field_name}]"
    exact = Map.get(Normalize.mapify(params), prefix)

    map =
      params
      |> Normalize.mapify()
      |> Enum.reduce(%{}, fn {key, value}, acc ->
        key = to_string(key)

        cond do
          String.starts_with?(key, prefix <> "[") ->
            subkey =
              key
              |> String.replace_prefix(prefix <> "[", "")
              |> String.trim_trailing("]")

            Map.put(acc, subkey, value)

          true ->
            acc
        end
      end)

    if map_size(map) > 0, do: map, else: exact
  end

  defp maybe_reset_offset(params, event) when event in [:search, :filter, :sort] do
    Map.drop(params, ["offset", :offset, "after", :after])
  end

  defp maybe_reset_offset(params, _event), do: params

  defp normalize_params(params) when is_map(params) do
    params
    |> Map.drop([
      "search",
      "sort",
      "limit",
      "offset",
      "after",
      "filters",
      "archived",
      :search,
      :sort,
      :limit,
      :offset,
      :filters,
      :archived
    ])
    |> stringify_keys()
  end

  defp normalize_params(_params), do: %{}

  defp stringify_keys(map) when is_map(map) do
    Map.new(map, fn {key, value} ->
      {
        if(is_atom(key), do: Atom.to_string(key), else: key),
        if(is_map(value), do: stringify_keys(value), else: value)
      }
    end)
  end

  defp stringify_keys(value), do: value

  defp sort_query_param([]), do: nil

  defp sort_query_param(sort) do
    Enum.map_join(sort, ",", fn
      {field, :desc} -> "-" <> Atom.to_string(field)
      {field, :asc} -> Atom.to_string(field)
      field when is_atom(field) -> Atom.to_string(field)
    end)
  end

  defp blank?(nil), do: true
  defp blank?(""), do: true
  defp blank?(value) when is_binary(value), do: String.trim(value) == ""
  defp blank?(_), do: false

  defp blank_query_value?(nil), do: true
  defp blank_query_value?(""), do: true

  defp blank_query_value?(value) when is_map(value),
    do: Enum.all?(value, fn {_k, v} -> blank_query_value?(v) end)

  defp blank_query_value?(_value), do: false

  defp flatten_query_param(key, value) when is_map(value) do
    value
    |> Enum.sort_by(fn {subkey, _subvalue} -> to_string(subkey) end)
    |> Enum.flat_map(fn {subkey, subvalue} ->
      flatten_query_param("#{key}[#{subkey}]", subvalue)
    end)
  end

  defp flatten_query_param(key, value), do: [{key, value}]
end
