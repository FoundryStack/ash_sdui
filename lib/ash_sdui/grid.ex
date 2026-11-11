defmodule AshSDUI.Grid do
  @moduledoc """
  Declarative grid and pivot recipe.

  A grid module declares where its model comes from and which Ash actions run
  when a person edits a cell, drops an item on another cell, runs an item
  action or a toolbar command:

      defmodule MyApp.UI.Grids.Indicators do
        use AshSDUI.Grid,
          source: [action: {MyApp.Budget, :indicator_view}, args: [budget_id: {:subject, :id}]],
          row_totals: [label: "Total"],
          edit: [
            action: {MyApp.Budget, :set_indicator_cell},
            args: [budget_id: {:subject, :id}, indicator_id: :row_id, period: {:column, :date}, value: :value]
          ]
      end

  The source returns a model `%{rows: [row], columns: [column], cells: %{{row_id, column_id} => cell}}`.

    * row: `id`, `label`, optional `parent_id` (rows form a tree), `tone`, `total?`
    * column: `id`, `label`, optional `drop?`, `tone`
    * cell: `value`, optional `editable?`, `reason`, `tone`, `hint`, `items`
    * item: `id`, `label`, optional `movable?`, `reason`, `actions`, `record`, `tone`

  Argument specs map grid events to action arguments: `:row_id`, `:column_id`,
  `:item_id`, `:to_row_id`, `:to_column_id`, `:value`, `{:row | :column | :item |
  :to_row | :to_column | :subject | :params | :inputs | :context, key}` and
  `{:const, value}`. `{:context, key}` reads the context, then its `assigns`.
  Grouped totals skip rows whose group key is nil.

  Column totals grouped by currency take `convert: [rate: {Module, :fun},
  targets: [name: [label: ..., to: arg_spec]]]`: the person switches between
  the targets, a target without `to` keeps one total per currency, one with
  `to` converts each row by `Module.fun(from, to, column, env)` (a rate, or nil
  when there is none: that currency then stays apart).

  `window` (default 100, `nil` for all) caps the rows rendered at once: past it
  the grid renders a window of fixed-height rows and its hook moves the window
  on scroll.

  An action is `{AshResource, :action_name}` or `{Module, :function}`; a plain
  module function is called with `(args, env)` and returns `{:ok, term}`,
  `:ok` or `{:error, reason}`.
  """

  defstruct id: "grid",
            source: nil,
            row_header: "",
            row_totals: nil,
            column_totals: nil,
            edit: nil,
            move: nil,
            item_actions: [],
            commands: [],
            collapsed: :none,
            format: nil,
            window: 100

  @type t :: %__MODULE__{}

  @keys [
    :id,
    :source,
    :row_header,
    :row_totals,
    :column_totals,
    :edit,
    :move,
    :item_actions,
    :commands,
    :collapsed,
    :format,
    :window
  ]

  defmacro __using__(opts) do
    quote do
      def __grid__, do: AshSDUI.Grid.new!(unquote(opts))
    end
  end

  @spec new!(keyword) :: t
  def new!(opts) do
    case Keyword.keys(opts) -- @keys do
      [] -> :ok
      unknown -> raise ArgumentError, "unknown AshSDUI.Grid options: #{inspect(unknown)}"
    end

    opts[:source] || raise ArgumentError, "AshSDUI.Grid requires :source"

    struct!(__MODULE__,
      id: Keyword.get(opts, :id, "grid"),
      source: Keyword.fetch!(opts, :source),
      row_header: Keyword.get(opts, :row_header, ""),
      row_totals: normalize_total(opts[:row_totals]),
      column_totals: normalize_total(opts[:column_totals]),
      edit: opts[:edit],
      move: opts[:move],
      item_actions: named(Keyword.get(opts, :item_actions, [])),
      commands: named(Keyword.get(opts, :commands, [])),
      collapsed: Keyword.get(opts, :collapsed, :none),
      format: opts[:format],
      window: Keyword.get(opts, :window, 100)
    )
  end

  defp normalize_total(nil), do: nil

  defp normalize_total(opts) do
    %{
      label: Keyword.get(opts, :label, "Total"),
      group_by: opts[:group_by],
      rows: Keyword.get(opts, :rows, :all),
      convert: normalize_convert(opts[:convert], opts[:group_by])
    }
  end

  defp normalize_convert(nil, _group_by), do: nil

  defp normalize_convert(_convert, nil),
    do: raise(ArgumentError, "AshSDUI.Grid totals :convert needs :group_by")

  defp normalize_convert(convert, _group_by) do
    targets =
      for {name, opts} <- Keyword.fetch!(convert, :targets) do
        %{name: name, label: Keyword.get(opts, :label, to_string(name)), to: opts[:to]}
      end

    %{rate: Keyword.fetch!(convert, :rate), targets: targets}
  end

  defp named(entries) do
    Enum.map(entries, fn {name, opts} ->
      opts
      |> Map.new()
      |> Map.put(:name, name)
      |> Map.put_new(:label, name |> to_string() |> String.capitalize())
      |> Map.put_new(:inputs, [])
    end)
  end

  @doc "Resolves a grid module or struct."
  def spec(%__MODULE__{} = grid), do: grid
  def spec(module) when is_atom(module), do: module.__grid__()

  @doc "Loads and indexes the grid model for `env`."
  def load(%__MODULE__{} = grid, env) do
    with {:ok, model} <- run(grid.source, env) do
      {:ok, index(grid, model, env)}
    end
  end

  defp index(grid, model, env) do
    rows = Enum.map(model.rows, &Map.put_new(&1, :parent_id, nil))
    columns = model.columns
    cells = model.cells
    children = Enum.group_by(rows, & &1.parent_id, & &1.id)

    items =
      for {{row_id, column_id}, cell} <- cells, item <- Map.get(cell, :items, []), into: %{} do
        {to_string(item.id), {row_id, column_id, item}}
      end

    %{
      rows: rows,
      row_index: Map.new(rows, &{to_string(&1.id), &1}),
      columns: columns,
      column_index: Map.new(columns, &{to_string(&1.id), &1}),
      cells: cells,
      children: children,
      items: items,
      actions: item_actions(grid, items, env),
      commands: Enum.map(grid.commands, &{&1, permission(&1, env, nil)}),
      row_totals: row_totals(grid, rows, columns, cells),
      column_totals: column_totals(grid, rows, columns, cells, children),
      converted_totals: converted_totals(grid, rows, columns, cells, children, env)
    }
  end

  @doc "Returns `{row, depth, has_children?}` for rows not hidden under a collapsed parent."
  def visible_rows(model, collapsed) do
    walk(model, Map.get(model.children, nil, []), 0, collapsed)
  end

  defp walk(model, ids, depth, collapsed) do
    Enum.flat_map(ids, fn id ->
      kids = Map.get(model.children, id, [])
      row = Map.fetch!(model.row_index, to_string(id))

      below =
        if MapSet.member?(collapsed, to_string(id)),
          do: [],
          else: walk(model, kids, depth + 1, collapsed)

      [{row, depth, kids != []} | below]
    end)
  end

  @doc "Ids of rows that start collapsed."
  def initial_collapsed(%__MODULE__{collapsed: :none}, _model), do: MapSet.new()

  def initial_collapsed(%__MODULE__{collapsed: :all}, model) do
    model.children |> Map.keys() |> Enum.reject(&is_nil/1) |> MapSet.new(&to_string/1)
  end

  def initial_collapsed(%__MODULE__{collapsed: ids}, _model), do: MapSet.new(ids, &to_string/1)

  defp row_totals(%{row_totals: nil}, _rows, _columns, _cells), do: %{}

  defp row_totals(_grid, rows, columns, cells) do
    for row <- rows, Map.get(row, :total?, true) != false, into: %{} do
      {row.id, add_all(Enum.map(columns, &cell_value(cells, row.id, &1.id)))}
    end
  end

  defp column_totals(%{column_totals: nil}, _rows, _columns, _cells, _children), do: %{}

  defp column_totals(%{column_totals: total}, rows, columns, cells, children) do
    rows = total_rows(total.rows, rows, children)

    Map.new(columns, fn column ->
      values = Enum.map(rows, &cell_value(cells, &1.id, column.id))
      {column.id, sum(values, total.group_by && Enum.map(rows, &group_key(total, &1)))}
    end)
  end

  defp converted_totals(
         %{column_totals: %{convert: %{} = convert} = total},
         rows,
         columns,
         cells,
         children,
         env
       ) do
    rows = total_rows(total.rows, rows, children)
    keys = Enum.map(rows, &group_key(total, &1))

    Map.new(convert.targets, fn target ->
      to = target.to && arg(target.to, env)

      totals =
        Map.new(columns, fn column ->
          values = Enum.map(rows, &cell_value(cells, &1.id, column.id))
          {column.id, converted(values, keys, to, convert.rate, column, env)}
        end)

      {target.name, totals}
    end)
  end

  defp converted_totals(_grid, _rows, _columns, _cells, _children, _env), do: %{}

  defp converted(values, keys, nil, _rate, _column, _env), do: sum(values, keys)

  defp converted(values, keys, to, {module, function}, column, env) do
    rates =
      for from <- Enum.uniq(keys), from != nil, from != to, into: %{to => 1} do
        {from, apply(module, function, [from, to, column, env])}
      end

    {values, keys} =
      values
      |> Enum.zip(keys)
      |> Enum.map(fn {value, key} ->
        case Map.get(rates, key) do
          nil -> {value, key}
          rate -> {convert(value, rate), to}
        end
      end)
      |> Enum.unzip()

    sum(values, keys)
  end

  defp convert(value, rate) when is_number(value) or is_struct(value, Decimal),
    do: Decimal.mult(to_decimal(value), to_decimal(rate))

  defp convert(value, _rate), do: value

  defp sum(values, nil), do: add_all(values)

  defp sum(values, keys) do
    values
    |> Enum.zip(keys)
    |> Enum.reject(&is_nil(elem(&1, 1)))
    |> Enum.group_by(&elem(&1, 1), &elem(&1, 0))
    |> Enum.sort_by(&to_string(elem(&1, 0)))
    |> Enum.map(fn {key, group} -> {key, add_all(group)} end)
  end

  defp total_rows(:all, rows, _children), do: rows
  defp total_rows(:roots, rows, _children), do: Enum.filter(rows, &is_nil(&1.parent_id))
  defp total_rows(:leaves, rows, children), do: Enum.reject(rows, &Map.has_key?(children, &1.id))

  defp group_key(%{group_by: {:row, key}}, row), do: Map.get(row, key)

  defp cell_value(cells, row_id, column_id) do
    case Map.get(cells, {row_id, column_id}) do
      %{value: value} -> value
      _ -> nil
    end
  end

  defp add_all(values) do
    values
    |> Enum.filter(&(is_number(&1) or is_struct(&1, Decimal)))
    |> Enum.reduce(nil, fn
      value, nil -> value
      value, acc -> Decimal.add(to_decimal(acc), to_decimal(value))
    end)
  end

  defp to_decimal(%Decimal{} = value), do: value
  defp to_decimal(value) when is_integer(value), do: Decimal.new(value)
  defp to_decimal(value) when is_float(value), do: Decimal.from_float(value)

  defp item_actions(%{item_actions: []}, _items, _env), do: %{}

  defp item_actions(grid, items, env) do
    Map.new(items, fn {id, {_row, _column, item}} ->
      offered = Map.get(item, :actions, Enum.map(grid.item_actions, & &1.name))

      actions =
        for action <- grid.item_actions,
            action.name in offered,
            do: {action, permission(action, env, Map.get(item, :record))}

      {id, actions}
    end)
  end

  @doc """
  Checks the actor's right to run an action spec, on `record` when given:
  `:ok`, or `{:forbidden, reason}` with the descriptions of the policies that
  apply. Anything other than a policy denial leaves the action to its run.
  """
  def permission(%{action: {resource, name}} = spec, env, record) do
    if Ash.Resource.Info.resource?(resource) do
      subject = if record, do: {record, name}, else: can_subject(resource, name, spec, env)
      opts = [tenant: tenant(env), return_forbidden_error?: true, maybe_is: true]

      case Ash.can(subject, actor(env), opts) do
        {:ok, false, error} -> {:forbidden, reason(error)}
        {:ok, false} -> {:forbidden, reason(%Ash.Error.Forbidden{})}
        _ -> :ok
      end
    else
      :ok
    end
  rescue
    _ -> :ok
  end

  def permission(_spec, _env, _record), do: :ok

  defp can_subject(resource, name, spec, env) do
    args = spec |> Map.get(:args, []) |> Map.new(fn {key, arg} -> {key, arg(arg, env)} end)
    opts = [actor: actor(env), tenant: tenant(env)]

    case Ash.Resource.Info.action(resource, name) do
      %{type: :action} -> Ash.ActionInput.for_action(resource, name, args, opts)
      %{type: :create} -> Ash.Changeset.for_create(resource, name, args, opts)
      _ -> {resource, name}
    end
  end

  @doc "Builds the event env for a grid event from ids sent by the client."
  def env(model, base, attrs) do
    base
    |> Map.merge(%{
      row: lookup(model.row_index, attrs[:row_id]),
      column: lookup(model.column_index, attrs[:column_id]),
      to_row: lookup(model.row_index, attrs[:to_row_id]),
      to_column: lookup(model.column_index, attrs[:to_column_id]),
      item: item(model, attrs[:item_id]),
      value: attrs[:value],
      inputs: attrs[:inputs] || %{}
    })
  end

  defp lookup(_index, nil), do: nil
  defp lookup(index, id), do: Map.get(index, to_string(id))

  defp item(_model, nil), do: nil

  defp item(model, id) do
    case Map.get(model.items, to_string(id)) do
      {_row, _column, item} -> item
      nil -> nil
    end
  end

  @doc "Runs an action spec (`[action: ..., args: ..., record: ...]`) against `env`."
  def run(spec, env) when is_list(spec), do: run(Map.new(spec), env)

  def run(%{action: {module, name}} = spec, env) do
    args = spec |> Map.get(:args, []) |> Map.new(fn {key, arg} -> {key, arg(arg, env)} end)

    if Ash.Resource.Info.resource?(module) do
      run_ash(module, name, args, spec, env)
    else
      apply(module, name, [args, env])
    end
    |> normalize_result()
  end

  defp run_ash(resource, name, args, spec, env) do
    opts = [actor: actor(env), tenant: tenant(env)]

    case Ash.Resource.Info.action(resource, name) do
      %{type: :action} ->
        resource |> Ash.ActionInput.for_action(name, args, opts) |> Ash.run_action()

      %{type: :create} ->
        resource |> Ash.Changeset.for_create(name, args, opts) |> Ash.create()

      %{type: :read} ->
        resource |> Ash.Query.for_read(name, args, opts) |> Ash.read()

      %{type: type} when type in [:update, :destroy] ->
        with {:ok, record} <- Ash.get(resource, arg(Map.fetch!(spec, :record), env), opts) do
          changeset = Ash.Changeset.for_action(record, name, args, opts)
          if type == :update, do: Ash.update(changeset), else: Ash.destroy(changeset)
        end

      nil ->
        {:error, "Unknown action #{inspect(name)} on #{inspect(resource)}"}
    end
  end

  defp normalize_result(:ok), do: {:ok, nil}
  defp normalize_result({:ok, _} = ok), do: ok
  defp normalize_result({:error, reason}), do: {:error, reason(reason)}

  defp var(value) when is_binary(value), do: value
  defp var(value) when is_list(value), do: Enum.map_join(value, ", ", &var/1)
  defp var(value), do: to_string(value)

  @doc "Turns an action error into text a person can read."
  def reason(%Ash.Error.Forbidden{errors: [_ | _] = errors}),
    do: errors |> Enum.map(&reason/1) |> Enum.uniq() |> Enum.join("; ")

  def reason(%Ash.Error.Forbidden{}), do: "You are not allowed to do this."

  def reason(%Ash.Error.Forbidden.Policy{policies: policies, facts: facts}) do
    policies
    |> Enum.filter(fn policy ->
      Enum.all?(
        List.wrap(policy.condition),
        &(Ash.Policy.Policy.fetch_fact(facts, &1) != {:ok, false})
      )
    end)
    |> Enum.map(& &1.description)
    |> Enum.reject(&is_nil/1)
    |> case do
      [] -> "You are not allowed to do this."
      descriptions -> Enum.join(descriptions, "; ")
    end
  end

  def reason(%{errors: [_ | _] = errors}),
    do: errors |> Enum.map(&reason/1) |> Enum.uniq() |> Enum.join("; ")

  def reason(%{message: message} = error) when is_binary(message) do
    case Map.get(error, :vars) do
      vars when is_list(vars) and vars != [] ->
        Enum.reduce(vars, message, fn {key, value}, acc ->
          String.replace(acc, "%{#{key}}", fn _ -> var(value) end)
        end)

      _ ->
        message
    end
  end

  def reason(error) when is_exception(error), do: Exception.message(error)
  def reason(reason) when is_binary(reason), do: reason
  def reason(reason), do: inspect(reason)

  @doc "Resolves one argument spec against `env`."
  def arg(:row_id, env), do: id(env.row)
  def arg(:column_id, env), do: id(env.column)
  def arg(:item_id, env), do: id(env.item)
  def arg(:to_row_id, env), do: id(env.to_row)
  def arg(:to_column_id, env), do: id(env.to_column)
  def arg(:value, env), do: env.value
  def arg({:const, value}, _env), do: value

  def arg({:context, key}, env) do
    context = env.context || %{}
    Map.get(context, key, get(Map.get(context, :assigns), key))
  end

  def arg({source, key}, env), do: get(Map.get(env, source), key)

  defp id(nil), do: nil
  defp id(map), do: map.id

  defp get(nil, _key), do: nil
  defp get(map, key) when is_map(map), do: Map.get(map, key, Map.get(map, to_string(key)))

  defp actor(env), do: env.context && Map.get(env.context, :actor)
  defp tenant(env), do: env.context && Map.get(env.context, :tenant)

  @doc "Default value formatting: grouped digits with two decimals, `-` for empty."
  def format(nil), do: "-"

  def format(%Decimal{} = value),
    do: value |> Decimal.round(2) |> Decimal.to_string(:normal) |> group()

  def format(value) when is_integer(value), do: format(Decimal.new(value))
  def format(value) when is_float(value), do: format(Decimal.from_float(value))
  def format(value), do: to_string(value)

  defp group(text) do
    {sign, text} =
      if String.starts_with?(text, "-"),
        do: {"-", String.trim_leading(text, "-")},
        else: {"", text}

    [int | frac] = String.split(text, ".")
    frac = frac |> List.first("") |> String.pad_trailing(2, "0")

    int =
      int
      |> String.reverse()
      |> String.graphemes()
      |> Enum.chunk_every(3)
      |> Enum.map_join(" ", &Enum.join/1)
      |> String.reverse()

    sign <> int <> "." <> frac
  end
end
