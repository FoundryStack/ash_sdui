defmodule SduiDemo.Treasury.Calendar do
  @moduledoc "Payment calendar model: accounts by days with forecast balances and cash gaps."

  require Ash.Query

  alias SduiDemo.Treasury.{CashAccount, Payment}

  @none "none"

  def build(%{organization: org, from: from, days: days}, context) do
    opts = Ash.Context.to_opts(context)

    accounts =
      CashAccount |> Ash.Query.filter(organization == ^org) |> Ash.Query.sort(position: :asc)

    with {:ok, accounts} <- Ash.read(accounts, opts),
         {:ok, payments} <- Ash.read(Ash.Query.filter(Payment, organization == ^org), opts) do
      dates = Enum.map(0..(days - 1), &Date.add(from, &1))
      {:ok, model(accounts, payments, from, dates)}
    end
  end

  defp model(accounts, payments, from, dates) do
    by_account = Enum.group_by(payments, & &1.account_id)
    columns = [%{id: "overdue", label: "Overdue", drop?: false} | Enum.map(dates, &day/1)]

    rows =
      Enum.map(
        accounts,
        &%{
          id: &1.id,
          label: "#{&1.name}, #{&1.currency}",
          account_id: &1.id,
          currency: &1.currency
        }
      ) ++
        if(Map.has_key?(by_account, nil),
          do: [%{id: @none, label: "Place not specified", account_id: nil, total?: false}],
          else: []
        )

    cells =
      Map.new(
        for row <- rows,
            column <- columns,
            do:
              {{row.id, column.id},
               cell(row, column, Map.get(by_account, row.account_id, []), accounts, from)}
      )

    %{rows: rows, columns: columns, cells: cells}
  end

  defp day(date),
    do: %{id: Date.to_iso8601(date), label: Calendar.strftime(date, "%a %d"), date: date}

  defp cell(_row, %{id: "overdue"}, payments, _accounts, from),
    do: %{
      items: payments |> Enum.filter(&(Date.compare(&1.date, from) == :lt)) |> Enum.map(&item/1)
    }

  defp cell(%{account_id: nil}, column, payments, _accounts, _from),
    do: %{items: payments |> Enum.filter(&(&1.date == column.date)) |> Enum.map(&item/1)}

  defp cell(row, column, payments, accounts, _from) do
    account = Enum.find(accounts, &(&1.id == row.account_id))

    forecast =
      payments
      |> Enum.filter(&(&1.status != :rejected and Date.compare(&1.date, column.date) != :gt))
      |> Enum.reduce(account.opening_balance, &Decimal.add(signed(&1), &2))

    items = payments |> Enum.filter(&(&1.date == column.date)) |> Enum.map(&item/1)
    Map.merge(%{value: forecast, items: items}, gap(forecast, account))
  end

  defp gap(forecast, account) do
    cond do
      Decimal.negative?(forecast) ->
        %{tone: :error, hint: "Cash gap"}

      Decimal.lt?(forecast, account.min_balance) ->
        %{
          tone: :warning,
          hint: "Below minimum balance #{AshSDUI.Grid.format(account.min_balance)}"
        }

      true ->
        %{}
    end
  end

  defp signed(%{direction: :inflow, amount: amount}), do: amount
  defp signed(%{direction: :outflow, amount: amount}), do: Decimal.negate(amount)

  defp item(payment) do
    %{
      id: payment.id,
      record: payment,
      label:
        "#{if payment.direction == :inflow, do: "+", else: "-"}#{AshSDUI.Grid.format(payment.amount)} #{payment.counterparty}",
      movable?: payment.source != :budget,
      reason: if(payment.source == :budget, do: "Budget lines move only with their budget"),
      actions: if(payment.status == :pending, do: [:approve, :reject], else: []),
      tone: %{pending: :warning, rejected: :muted}[payment.status]
    }
  end
end
