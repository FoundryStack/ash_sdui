defmodule SduiDemoWeb.Live.GridScreensTest do
  use SduiDemoWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  require Ash.Query

  alias AshSDUI.Grid
  alias SduiDemo.Budgeting
  alias SduiDemo.Treasury

  defp codes(budget) do
    Budgeting.Indicator
    |> Ash.Query.filter(tree_id == ^budget.tree_id)
    |> Ash.read!()
    |> Map.new(&{&1.code, &1.id})
  end

  defp cell(view, row, column), do: element(view, "[data-cell='#{row}|#{column}']")

  defp reason(view, row, column) do
    view
    |> element("[data-cell='#{row}|#{column}'] [data-tip]")
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.attribute("data-tip")
    |> List.first()
  end

  defp timed(conn, budget, label) do
    {:ok, warm} = Budgeting.Seed.pnl()
    {:ok, _view, _html} = live(conn, "/budgets/#{warm.id}/indicators")

    {micros, {:ok, view, html}} =
      :timer.tc(fn -> live(conn, "/budgets/#{budget.id}/indicators") end)

    {render_micros, _} = :timer.tc(fn -> render(view) end)

    IO.puts(
      "\n#{label}: mount+render #{div(micros, 1000)} ms, re-render #{div(render_micros, 1000)} ms, #{div(byte_size(html), 1024)} KB"
    )

    view
  end

  defp edit(view, row, column, value) do
    assert has_element?(view, "[data-cell='#{row}|#{column}'] [data-editable]")

    view
    |> element("[data-grid='indicators']")
    |> render_hook("edit", %{cell: "#{row}|#{column}"})

    view |> element("[data-cell='#{row}|#{column}'] form") |> render_submit(%{value: value})
  end

  describe "budget indicators pivot" do
    setup %{conn: conn} do
      {:ok, budget} = Budgeting.Seed.pnl()
      {:ok, view, _html} = live(conn, "/budgets/#{budget.id}/indicators")
      %{view: view, budget: budget, ids: codes(budget)}
    end

    test "renders the indicator tree and collapses a group", %{view: view, ids: ids} do
      assert has_element?(view, "[data-row='#{ids["REV"]}']")
      assert has_element?(view, "[data-row='#{ids["MARGIN"]}']")

      view |> element("[data-grid-toggle='#{ids["GP"]}']") |> render_click()
      refute has_element?(view, "[data-row='#{ids["REV"]}']")
      refute has_element?(view, "[data-row='#{ids["COGS"]}']")
      assert has_element?(view, "[data-row='#{ids["GP"]}']")
      assert has_element?(view, "[data-row='#{ids["ADM"]}']")

      view |> element("[data-grid-toggle='#{ids["NP"]}']") |> render_click()
      refute has_element?(view, "[data-row='#{ids["ADM"]}']")

      view |> element("[data-grid-toggle='#{ids["NP"]}']") |> render_click()
      view |> element("[data-grid-toggle='#{ids["GP"]}']") |> render_click()
      assert has_element?(view, "[data-row='#{ids["REV"]}']")
    end

    test "columns follow the budget periods", %{conn: conn, view: view} do
      assert has_element?(view, "[data-column='2026-01-01']", "Jan 2026")
      assert has_element?(view, "[data-column='2026-06-01']", "Jun 2026")
      refute has_element?(view, "[data-column='2026-07-01']")

      {:ok, long} = Budgeting.Seed.large(1, 1, 9)
      {:ok, view, _html} = live(conn, "/budgets/#{long.id}/indicators")
      assert has_element?(view, "[data-column='2026-09-01']", "Sep 2026")
      refute has_element?(view, "[data-column='2026-10-01']")
    end

    test "leaf cells are editable, group, formula and multi-line cells say why not", %{
      view: view,
      ids: ids
    } do
      assert has_element?(view, "[data-cell='#{ids["REV"]}|2026-01-01'] [data-editable]")

      assert reason(view, ids["GP"], "2026-01-01") == "Group: computed from its children"
      assert reason(view, ids["MARGIN"], "2026-01-01") == "Formula: [GP] / [REV] * 100"

      assert reason(view, ids["ADM"], "2026-03-01") ==
               "Several lines by account 7010 Administrative in Mar 2026: edit them in section Expenses"

      refute has_element?(view, "[data-cell='#{ids["GP"]}|2026-01-01'] [data-editable]")
      refute has_element?(view, "[data-cell='#{ids["ADM"]}|2026-03-01'] [data-editable]")
    end

    test "a cell edit writes the budget line and recomputes groups and totals", %{
      view: view,
      budget: budget,
      ids: ids
    } do
      edit(view, ids["REV"], "2026-02-01", "123456")

      assert render(cell(view, ids["REV"], "2026-02-01")) =~ "123 456.00"
      assert render(cell(view, ids["GP"], "2026-02-01")) =~ "63 456.00"

      assert render(element(view, "[data-row-total='#{ids["REV"]}']")) =~
               Grid.format(Decimal.new(693_456))

      lines =
        Budgeting.BudgetLine
        |> Ash.Query.filter(
          budget_id == ^budget.id and account == "4010" and date == ^~D[2026-02-01]
        )
        |> Ash.read!()

      assert [%{amount: amount}] = lines
      assert Decimal.eq?(amount, 123_456)
    end

    test "recalculate by links sets cost of goods from revenue", %{view: view, ids: ids} do
      edit(view, ids["REV"], "2026-01-01", "200000")

      view |> element("[data-grid-command='recalc']") |> render_click()

      assert has_element?(view, "[data-grid-notice]", "Recalculate by links: done.")
      assert render(cell(view, ids["COGS"], "2026-01-01")) =~ "110 000.00"
      assert render(cell(view, ids["COGS"], "2026-02-01")) =~ "57 750.00"
    end

    test "recalculating needs the finance role", %{conn: conn, budget: budget, ids: ids} do
      {:ok, view, _html} = live(conn, "/budgets/#{budget.id}/indicators?as=cashier")

      assert has_element?(
               view,
               "[data-grid-command='recalc'][disabled][data-disabled-reason='Only finance recalculates by links']"
             )

      render_hook(element(view, "[data-grid='indicators']"), "command", %{command: "recalc"})
      assert has_element?(view, "[data-grid-notice]", "Only finance recalculates by links")
      assert render(cell(view, ids["COGS"], "2026-01-01")) =~ "60 000.00"
    end

    test "renders 200 rows by 24 periods", %{conn: conn} do
      {:ok, budget} = Budgeting.Seed.large(10, 19, 24)
      ids = codes(budget)
      assert map_size(ids) == 200

      view = timed(conn, budget, "200x24")
      last = "[data-cell='#{ids["L10-19"]}|2026-01-01'] [data-editable]"

      assert has_element?(view, "[data-column='2027-12-01']")
      refute has_element?(view, last)

      view |> element("[data-grid='indicators']") |> render_hook("window", %{offset: 150})
      assert has_element?(view, last)
      refute has_element?(view, "[data-row='#{ids["L1-1"]}']")
    end

    test "renders 3,000 budget lines by 12 periods", %{conn: conn} do
      {:ok, budget} = Budgeting.Seed.large(10, 25, 12)
      timed(conn, budget, "3000 lines (260 rows) x12")
    end

    test "renders 3,000 rows by 12 periods", %{conn: conn} do
      {:ok, budget} = Budgeting.Seed.large(100, 29, 12)
      ids = codes(budget)
      assert map_size(ids) == 3000

      view = timed(conn, budget, "3000 rows x12")
      assert has_element?(view, "[data-cell='#{ids["L1-1"]}|2026-12-01'] [data-editable]")
    end
  end

  describe "payment calendar" do
    setup do
      org = "Org #{System.unique_integer([:positive])}"
      {:ok, seed} = Treasury.Seed.seed(org, ~D[2026-03-02])
      %{org: org, accounts: seed.accounts, payments: seed.payments}
    end

    defp calendar(conn, org, as) do
      {:ok, view, _html} =
        live(conn, "/treasury/calendar?org=#{URI.encode_www_form(org)}&as=#{as}")

      view
    end

    defp move(view, item, row, column) do
      view
      |> element("[data-grid='calendar']")
      |> render_hook("move", %{item_id: item, row_id: row, column_id: column})

      render_async(view)
    end

    defp item(view, row, column, payment),
      do: has_element?(view, "[data-cell='#{row}|#{column}'] [data-grid-item='#{payment.id}']")

    test "shows forecast balances, cash gaps and totals per currency",
         %{conn: conn, org: org} = ctx do
      view = calendar(conn, org, "anna")
      %{cash: cash, bank: bank} = ctx.accounts

      assert has_element?(view, "[data-column='overdue']", "Overdue")
      assert item(view, bank.id, "overdue", ctx.payments.overdue)
      assert item(view, "none", "2026-03-04", ctx.payments.courier)
      assert has_element?(view, "[data-cell='#{cash.id}|2026-03-05'] [data-hint]", "Cash gap")

      assert has_element?(
               view,
               "[data-cell='#{bank.id}|2026-03-04'] [data-hint]",
               "Below minimum balance 100 000.00"
             )

      assert has_element?(view, "[data-column-total='2026-03-02'] [data-total-group='RUB']")
      assert has_element?(view, "[data-column-total='2026-03-02'] [data-total-group='USD']")
    end

    test "switches forecast totals between place, accounting and roubles",
         %{conn: conn, org: org} do
      view = calendar(conn, org, "anna")
      total = "[data-column-total='2026-03-02']"

      assert has_element?(view, "[data-total-target='place'][aria-pressed='true']")
      assert has_element?(view, "#{total} [data-total-group='RUB']", "341 000.00 RUB")
      assert has_element?(view, "#{total} [data-total-group='USD']", "10 000.00 USD")

      view |> element("[data-total-target='roubles']") |> render_click()
      assert has_element?(view, "#{total} [data-total-group='RUB']", "1 241 000.00 RUB")
      refute has_element?(view, "#{total} [data-total-group='USD']")

      view |> element("[data-total-target='accounting']") |> render_click()
      assert has_element?(view, "#{total} [data-total-group='USD']", "13 788.89 USD")
      refute has_element?(view, "#{total} [data-total-group='RUB']")
    end

    test "dragging a payment to another day re-posts it", %{conn: conn, org: org} = ctx do
      view = calendar(conn, org, "anna")
      bank = ctx.accounts.bank
      supplier = ctx.payments.supplier

      move(view, supplier.id, bank.id, "2026-03-05")

      assert item(view, bank.id, "2026-03-05", supplier)
      refute item(view, bank.id, "2026-03-04", supplier)
      assert Ash.get!(Treasury.Payment, supplier.id, authorize?: false).date == ~D[2026-03-05]
    end

    test "a rejected drop snaps back and shows the reason", %{conn: conn, org: org} = ctx do
      view = calendar(conn, org, "anna")
      %{bank: bank, usd: usd, cash: cash} = ctx.accounts
      %{supplier: supplier, rent: rent, taxes: taxes} = ctx.payments

      move(view, supplier.id, usd.id, "2026-03-04")
      assert item(view, bank.id, "2026-03-04", supplier)
      refute item(view, usd.id, "2026-03-04", supplier)

      assert has_element?(
               view,
               "[data-rejected='#{supplier.id}']",
               "Can only move to an account in RUB of #{org}"
             )

      move(view, rent.id, cash.id, "2026-03-06")
      assert item(view, cash.id, "2026-03-05", rent)

      assert has_element?(
               view,
               "[data-rejected='#{rent.id}']",
               "Only the author changes a request with an approval route"
             )

      move(view, taxes.id, bank.id, "2026-03-07")

      assert has_element?(
               view,
               "[data-rejected='#{taxes.id}']",
               "Budget lines move only with their budget"
             )

      move(view, supplier.id, bank.id, "overdue")

      assert has_element?(
               view,
               "[data-rejected='#{supplier.id}']",
               "cannot be dropped on Overdue"
             )

      assert Ash.get!(Treasury.Payment, supplier.id, authorize?: false).date == ~D[2026-03-04]
    end

    test "the approver approves a request", %{conn: conn, org: org} = ctx do
      supplier = ctx.payments.supplier

      anna = calendar(conn, org, "anna")
      approve = "[data-item-action='#{supplier.id}|approve']"

      assert has_element?(
               anna,
               "#{approve}[disabled][data-disabled-reason='Only the assigned approver approves or rejects']"
             )

      view = calendar(conn, org, "boss")
      view |> element("[data-item-action='#{supplier.id}|approve']") |> render_click()

      refute has_element?(view, "[data-item-action='#{supplier.id}|approve']")
      assert Ash.get!(Treasury.Payment, supplier.id, authorize?: false).status == :approved
    end

    test "rejecting needs a comment", %{conn: conn, org: org} = ctx do
      supplier = ctx.payments.supplier
      view = calendar(conn, org, "boss")
      view |> element("[data-item-action='#{supplier.id}|reject']") |> render_click()

      form = element(view, "[data-action-form='#{supplier.id}|reject']")
      render_submit(form, %{inputs: %{comment: ""}})
      assert has_element?(view, "[data-action-error]", "Give a reason for the rejection")
      assert Ash.get!(Treasury.Payment, supplier.id, authorize?: false).status == :pending

      render_submit(form, %{inputs: %{comment: "Over the limit"}})
      payment = Ash.get!(Treasury.Payment, supplier.id, authorize?: false)
      assert {payment.status, payment.comment} == {:rejected, "Over the limit"}
      refute has_element?(view, "[data-action-form='#{supplier.id}|reject']")
    end

    test "a cashier sees only the accounts they hold", %{conn: conn, org: org} = ctx do
      view = calendar(conn, org, "cashier")
      %{cash: cash, bank: bank, usd: usd} = ctx.accounts

      assert has_element?(view, "[data-row='#{cash.id}']")
      refute has_element?(view, "[data-row='#{bank.id}']")
      refute has_element?(view, "[data-row='#{usd.id}']")
      refute has_element?(view, "[data-row='none']")
      refute has_element?(view, "[data-total-group='USD']")

      assert has_element?(
               view,
               "[data-column-total='2026-03-02'] [data-total-group='RUB']",
               "50 000.00"
             )
    end
  end
end
