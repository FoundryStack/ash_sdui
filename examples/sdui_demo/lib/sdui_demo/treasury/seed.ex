defmodule SduiDemo.Treasury.Seed do
  @moduledoc "Demo organization with accounts and payments around a start date."

  require Ash.Query

  alias SduiDemo.Treasury.{CashAccount, Payment}

  @org "Resher LLC"

  def org, do: @org

  @from "2026-03-02"

  def demo_from, do: @from

  @doc "Demo sign-in stand-in: the cashier holds the organization's main cash only."
  def actor(name, org \\ @org)
  def actor("cashier", org), do: %{id: "cashier", role: :cashier, account_ids: main_cash(org)}

  def actor(name, _org) when name in ["anna", "boss", "olga"],
    do: %{id: name, role: :finance, account_ids: []}

  def actor(_name, _org), do: nil

  defp main_cash(org) do
    CashAccount
    |> Ash.Query.filter(organization == ^org and name == "Main cash")
    |> Ash.read!(authorize?: false)
    |> Enum.map(& &1.id)
  end

  def accounting_currency(_org), do: "USD"

  def ensure_demo do
    case Ash.read(Ash.Query.filter(CashAccount, organization == ^@org), authorize?: false) do
      {:ok, [_ | _]} -> :ok
      _ -> seed(@org, Date.from_iso8601!(@from))
    end
  end

  def seed(org, from) do
    cash = account!(org, "Main cash", "RUB", 50_000, 20_000, 0)
    bank = account!(org, "Bank", "RUB", 300_000, 100_000, 1)
    usd = account!(org, "Bank", "USD", 10_000, 0, 2)

    payments = %{
      order:
        payment!(org, bank, 1, from, :inflow, 120_000, "Client A",
          source: :order,
          author_id: "anna"
        ),
      supplier: pending!(org, bank, 2, from, 400_000, "Supplier B", "anna"),
      rent: pending!(org, cash, 3, from, 70_000, "Rent", "olga"),
      taxes: payment!(org, bank, 4, from, :outflow, 5_000, "Taxes", source: :budget),
      usd: payment!(org, usd, 1, from, :inflow, 3_000, "Client C", source: :order),
      overdue: payment!(org, bank, -2, from, :outflow, 9_000, "Supplier D", source: :order),
      courier: payment!(org, nil, 2, from, :outflow, 1_500, "Courier", source: :order)
    }

    {:ok, %{accounts: %{cash: cash, bank: bank, usd: usd}, payments: payments}}
  end

  defp account!(org, name, currency, opening, min, position) do
    CashAccount
    |> Ash.Changeset.for_create(:create, %{
      organization: org,
      name: name,
      currency: currency,
      opening_balance: opening,
      min_balance: min,
      position: position
    })
    |> Ash.create!(authorize?: false)
  end

  defp pending!(org, account, shift, from, amount, counterparty, author),
    do:
      payment!(org, account, shift, from, :outflow, amount, counterparty,
        source: :request,
        author_id: author,
        approver_id: "boss",
        status: :pending
      )

  defp payment!(org, account, shift, from, direction, amount, counterparty, attrs) do
    base = %{
      organization: org,
      account_id: account && account.id,
      currency: (account && account.currency) || "RUB",
      date: Date.add(from, shift),
      direction: direction,
      amount: amount,
      counterparty: counterparty
    }

    Payment
    |> Ash.Changeset.for_create(:create, Map.merge(base, Map.new(attrs)))
    |> Ash.create!(authorize?: false)
  end
end
