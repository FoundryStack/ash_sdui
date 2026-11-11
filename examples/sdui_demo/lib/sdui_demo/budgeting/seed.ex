defmodule SduiDemo.Budgeting.Seed do
  @moduledoc "Demo and benchmark budgets for the indicators pivot."

  alias SduiDemo.Budgeting.{Budget, BudgetLine, Indicator, IndicatorLink}

  @demo_id "6d1f5d3e-8a0b-4f45-9c61-3b1d3a0b0001"

  def demo_id, do: @demo_id

  def ensure_demo do
    case Ash.get(Budget, @demo_id) do
      {:ok, budget} -> {:ok, budget}
      _ -> pnl(id: @demo_id)
    end
  end

  def pnl(opts \\ []) do
    tree = "pnl-" <> Ash.UUID.generate()
    budget = budget!(opts, tree, 6)

    np = indicator!(tree, "NP", "Net profit", :group, 0)
    gp = indicator!(tree, "GP", "Gross profit", :group, 1, parent_id: np.id)
    rev = indicator!(tree, "REV", "Revenue", :income, 2, parent_id: gp.id, account: "4010")

    cogs =
      indicator!(tree, "COGS", "Cost of goods", :expense, 3, parent_id: gp.id, account: "5010")

    indicator!(tree, "ADM", "Administrative", :expense, 4, parent_id: np.id, account: "7010")
    indicator!(tree, "MARGIN", "Gross margin, %", :formula, 5, formula: "[GP] / [REV] * 100")

    lines =
      for i <- 0..(budget.periods - 1) do
        date = Date.shift(budget.starts_on, month: i)

        [
          line(budget, :income, "4010", date, 100_000 + i * 5_000),
          line(budget, :expense, "5010", date, 60_000),
          line(budget, :expense, "7010", date, 15_000)
        ]
      end

    extra = line(budget, :expense, "7010", Date.shift(budget.starts_on, month: 2), 2_500)
    Ash.bulk_create!([extra | List.flatten(lines)], BudgetLine, :create)

    IndicatorLink
    |> Ash.Changeset.for_create(:create, %{
      tree_id: tree,
      source_id: rev.id,
      target_id: cogs.id,
      coefficient: "0.55"
    })
    |> Ash.create!()

    {:ok, budget}
  end

  def large(groups, leaves, periods) do
    tree = "large-" <> Ash.UUID.generate()
    budget = budget!([], tree, periods)

    lines =
      Enum.flat_map(1..groups, fn g ->
        group = indicator!(tree, "G#{g}", "Group #{g}", :group, g * 1000)

        Enum.flat_map(1..leaves, fn l ->
          account = "#{g}-#{l}"
          attrs = [parent_id: group.id, account: account]
          indicator!(tree, "L#{g}-#{l}", "Item #{g}.#{l}", :income, g * 1000 + l, attrs)

          for i <- 0..(periods - 1),
              do:
                line(
                  budget,
                  :income,
                  account,
                  Date.shift(budget.starts_on, month: i),
                  g * 100 + l
                )
        end)
      end)

    Ash.bulk_create!(lines, BudgetLine, :create)
    {:ok, budget}
  end

  defp budget!(opts, tree, periods) do
    attrs = %{name: "Budget 2026", tree_id: tree, starts_on: ~D[2026-01-01], periods: periods}
    attrs = if opts[:id], do: Map.put(attrs, :id, opts[:id]), else: attrs
    Budget |> Ash.Changeset.for_create(:create, attrs) |> Ash.create!()
  end

  defp indicator!(tree, code, name, kind, position, attrs \\ []) do
    base = %{tree_id: tree, code: code, name: name, kind: kind, position: position}

    Indicator
    |> Ash.Changeset.for_create(:create, Map.merge(base, Map.new(attrs)))
    |> Ash.create!()
  end

  defp line(budget, section, account, date, amount),
    do: %{budget_id: budget.id, section: section, account: account, date: date, amount: amount}
end
