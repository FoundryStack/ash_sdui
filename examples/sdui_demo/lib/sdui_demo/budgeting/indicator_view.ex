defmodule SduiDemo.Budgeting.IndicatorView do
  @moduledoc "Indicator tree over budget lines by planning period, and the writes behind its cells."

  alias SduiDemo.Budgeting.{Budget, BudgetLine, Indicator, IndicatorLink}

  def load(budget_id, context) do
    opts = Ash.Context.to_opts(context)

    with {:ok, budget} <- Ash.get(Budget, budget_id, opts),
         {:ok, indicators} <- read(Indicator, [tree_id: budget.tree_id], opts),
         {:ok, lines} <- read(BudgetLine, [budget_id: budget.id], opts) do
      {:ok, build(budget, indicators, lines)}
    end
  end

  def build(budget, indicators, lines) do
    periods = periods(budget)
    by_source = Enum.group_by(lines, &{&1.section, &1.account, Date.beginning_of_month(&1.date)})
    env = %{children: Enum.group_by(indicators, & &1.parent_id), by_source: by_source}

    columns =
      Enum.map(
        periods,
        &%{id: Date.to_iso8601(&1), label: Calendar.strftime(&1, "%b %Y"), date: &1}
      )

    cells =
      for period <- periods,
          env = Map.put(env, :period, period),
          {indicator, value} <- period_values(indicators, env),
          into: %{} do
        {{indicator.id, Date.to_iso8601(period)}, cell(indicator, value, env)}
      end

    %{rows: Enum.map(indicators, &row/1), columns: columns, cells: cells}
  end

  defp periods(budget),
    do: for(i <- 0..(budget.periods - 1), do: Date.shift(budget.starts_on, month: i))

  defp row(indicator) do
    %{
      id: indicator.id,
      label: indicator.name,
      parent_id: indicator.parent_id,
      tone: %{group: :group, formula: :muted}[indicator.kind],
      total?: indicator.kind != :formula
    }
  end

  defp period_values(indicators, env) do
    plain = for i <- indicators, i.kind != :formula, do: {i, value(i, env)}
    by_code = Map.new(plain, fn {i, v} -> {i.code, v} end)

    {formulas, _} =
      indicators
      |> Enum.filter(&(&1.kind == :formula))
      |> Enum.map_reduce(by_code, fn i, codes ->
        v = evaluate(i.formula, codes)
        {{i, v}, Map.put(codes, i.code, v)}
      end)

    plain ++ formulas
  end

  defp value(%{kind: :group} = indicator, env) do
    env.children
    |> Map.get(indicator.id, [])
    |> Enum.reduce(Decimal.new(0), fn child, acc ->
      case child.kind do
        :formula -> acc
        :expense -> Decimal.sub(acc, value(child, env) || 0)
        _ -> Decimal.add(acc, value(child, env) || 0)
      end
    end)
  end

  defp value(indicator, env) do
    case lines(indicator, env) do
      [] -> nil
      lines -> Enum.reduce(lines, Decimal.new(0), &Decimal.add(&1.amount, &2))
    end
  end

  defp lines(indicator, env),
    do: Map.get(env.by_source, {indicator.kind, indicator.account, env.period}, [])

  defp cell(%{kind: :group}, value, _env),
    do: %{value: value, reason: "Group: computed from its children"}

  defp cell(%{kind: :formula} = indicator, value, _env),
    do: %{value: value, reason: "Formula: #{indicator.formula}"}

  defp cell(indicator, value, env) do
    case lines(indicator, env) do
      [_, _ | _] -> %{value: value, reason: several_lines(indicator, env.period), tone: :muted}
      _ -> %{value: value, editable?: true}
    end
  end

  defp several_lines(indicator, period) do
    "Several lines by account #{indicator.account} #{indicator.name} in " <>
      "#{Calendar.strftime(period, "%b %Y")}: edit them in section #{section_name(indicator.kind)}"
  end

  defp section_name(:income), do: "Income"
  defp section_name(:expense), do: "Expenses"

  @doc "Evaluates `[CODE]`, numbers, + - * / with precedence; nil when a value is empty or divided by zero."
  def evaluate(formula, codes) do
    tokens =
      ~r/\[([^\]]+)\]|\d+(?:\.\d+)?|[-+*\/]/
      |> Regex.scan(formula)
      |> Enum.map(fn
        [_, code] -> {:ref, code}
        [token] -> token
      end)

    {value, []} = expr(tokens, codes)
    Decimal.round(value, 2)
  catch
    :empty -> nil
  end

  defp expr(tokens, codes) do
    {value, rest} = term(tokens, codes)
    expr_rest(value, rest, codes)
  end

  defp expr_rest(acc, [op | rest], codes) when op in ["+", "-"] do
    {value, rest} = term(rest, codes)

    expr_rest(
      if(op == "+", do: Decimal.add(acc, value), else: Decimal.sub(acc, value)),
      rest,
      codes
    )
  end

  defp expr_rest(acc, rest, _codes), do: {acc, rest}

  defp term(tokens, codes) do
    {value, rest} = factor(tokens, codes)
    term_rest(value, rest, codes)
  end

  defp term_rest(acc, ["*" | rest], codes) do
    {value, rest} = factor(rest, codes)
    term_rest(Decimal.mult(acc, value), rest, codes)
  end

  defp term_rest(acc, ["/" | rest], codes) do
    {value, rest} = factor(rest, codes)

    if Decimal.eq?(value, 0),
      do: throw(:empty),
      else: term_rest(Decimal.div(acc, value), rest, codes)
  end

  defp term_rest(acc, rest, _codes), do: {acc, rest}

  defp factor([{:ref, code} | rest], codes), do: {Map.get(codes, code) || throw(:empty), rest}

  defp factor(["-" | rest], codes),
    do: factor(rest, codes) |> then(fn {v, r} -> {Decimal.negate(v), r} end)

  defp factor([number | rest], _codes), do: {Decimal.new(number), rest}

  def set_cell(args, context) do
    opts = Ash.Context.to_opts(context)
    period = Date.beginning_of_month(args.period)

    with {:ok, budget} <- Ash.get(Budget, args.budget_id, opts),
         {:ok, indicator} <- Ash.get(Indicator, args.indicator_id, opts),
         :ok <- check_cell(budget, indicator, period),
         {:ok, lines} <- period_lines(budget, indicator, period, opts) do
      write(lines, budget, indicator, period, args.value, opts)
    end
  end

  defp check_cell(_budget, %{kind: kind}, _period) when kind not in [:income, :expense],
    do: invalid("Group and formula cells are computed and cannot be edited")

  defp check_cell(budget, _indicator, period) do
    if period in periods(budget), do: :ok, else: invalid("The period is outside the budget")
  end

  defp period_lines(budget, indicator, period, opts) do
    with {:ok, lines} <-
           read(
             BudgetLine,
             [budget_id: budget.id, section: indicator.kind, account: indicator.account],
             opts
           ) do
      {:ok, Enum.filter(lines, &(Date.beginning_of_month(&1.date) == period))}
    end
  end

  defp write([], budget, indicator, period, value, opts) do
    if Decimal.eq?(value, 0) do
      {:ok, nil}
    else
      BudgetLine
      |> Ash.Changeset.for_create(
        :create,
        %{
          budget_id: budget.id,
          section: indicator.kind,
          account: indicator.account,
          date: period,
          amount: value
        },
        opts
      )
      |> Ash.create()
    end
  end

  defp write([line], _budget, _indicator, _period, value, opts) do
    if Decimal.eq?(value, 0),
      do: Ash.destroy(line, opts),
      else: line |> Ash.Changeset.for_update(:update, %{amount: value}, opts) |> Ash.update()
  end

  defp write(_lines, _budget, indicator, period, _value, _opts),
    do: invalid(several_lines(indicator, period))

  def apply_links(budget_id, context) do
    opts = Ash.Context.to_opts(context)

    with {:ok, budget} <- Ash.get(Budget, budget_id, opts),
         {:ok, indicators} <- read(Indicator, [tree_id: budget.tree_id], opts),
         {:ok, links} <- read(IndicatorLink, [tree_id: budget.tree_id], opts) do
      by_id = Map.new(indicators, &{&1.id, &1})

      Enum.reduce_while(links, {:ok, 0}, fn link, {:ok, count} ->
        case apply_link(budget, link, by_id[link.target_id], context, opts) do
          :ok -> {:cont, {:ok, count + 1}}
          error -> {:halt, error}
        end
      end)
    end
  end

  defp apply_link(budget, link, target, context, opts) do
    {:ok, view} = load(budget.id, context)

    Enum.reduce_while(view.columns, :ok, fn column, :ok ->
      source = get_in(view.cells, [{link.source_id, column.id}, :value]) || Decimal.new(0)
      value = source |> Decimal.mult(link.coefficient) |> Decimal.round(2)

      with {:ok, lines} <- period_lines(budget, target, column.date, opts),
           :ok <- Enum.each(lines, &Ash.destroy!(&1, opts)),
           {:ok, _} <- write([], budget, target, column.date, value, opts) do
        {:cont, :ok}
      else
        error -> {:halt, error}
      end
    end)
  end

  defp read(resource, filter, opts) do
    resource
    |> Ash.Query.do_filter(filter)
    |> Ash.Query.sort(Enum.filter([position: :asc], fn _ -> resource == Indicator end))
    |> Ash.read(opts)
  end

  defp invalid(message),
    do: {:error, Ash.Error.Changes.InvalidArgument.exception(field: :value, message: message)}
end
