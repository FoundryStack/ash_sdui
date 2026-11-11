defmodule SduiDemoWeb.Live.SalesOrderLiveTest do
  use SduiDemoWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias SduiDemo.Sales.{Manager, Order, OrderLine, PaymentPlanRow}

  @form "form[phx-submit=save]"

  setup do
    AshSDUI.Registry.init_table()
    {:ok, SduiDemo.Sales.Seed.seed!()}
  end

  defp open(conn, order, actor \\ "ivanov") do
    conn
    |> Plug.Test.init_test_session(%{"sales_actor" => actor})
    |> live("/sales/orders/#{order.id}")
  end

  defp cell?(view, row, col, text),
    do: has_element?(view, "#line-items-lines-row-#{row} td[data-col=#{col}]", text)

  defp total?(view, col, text),
    do: has_element?(view, "#line-items-lines-totals td[data-col=#{col}]", text)

  defp value?(view, name, value),
    do: has_element?(view, "input[name='#{name}'][value='#{value}']")

  defp reload(order), do: Ash.get!(Order, order.id, load: [:lines, :payment_plan])

  defp click_intent(view, label),
    do: view |> element("[data-testid=intent-bar] button", label) |> render_click()

  describe "1. header and line grid" do
    test "computes amounts with VAT included and totals them", %{conn: conn, order: order} do
      {:ok, view, _html} = open(conn, order)

      assert cell?(view, 0, :amount, "2850.00")
      assert cell?(view, 0, :vat, "513.93")
      assert cell?(view, 0, :total, "2850.00")
      assert total?(view, :total, "2850.00")
    end

    test "number and stage show read-only and are not submitted", %{conn: conn, order: order} do
      {:ok, view, _html} = open(conn, order)

      assert has_element?(view, "input[data-display=number][readonly][value='SO-0001']")
      assert has_element?(view, "input[data-display=stage][readonly][value='Request']")
      refute has_element?(view, "input[name='order[number]']")
      refute has_element?(view, "[name='order[stage]']")

      view |> form(@form, order: %{customer: "Acme"}) |> render_submit()

      assert %Order{customer: "Acme", number: "SO-0001", stage: :request} = reload(order)
    end

    test "VAT on top adds VAT to the total", %{conn: conn, order: order} do
      {:ok, view, _html} = open(conn, order)

      view |> form(@form, order: %{prices_include_vat: "false"}) |> render_change()

      assert cell?(view, 0, :vat, "627.00")
      assert cell?(view, 0, :total, "3477.00")
      assert total?(view, :vat, "627.00")
    end

    test "changing currency takes its rate and recalculates every line", %{
      conn: conn,
      order: order,
      currencies: %{usd: usd}
    } do
      {:ok, view, _html} = open(conn, order)

      html = view |> form(@form, order: %{currency_id: usd.id}) |> render_change()

      assert html =~ "Prices recalculated at rate 92.0000"
      assert value?(view, "order[rate]", "92.0000")
      assert value?(view, "order[lines][0][price]", "10.87")
      assert cell?(view, 0, :amount, "30.98")
    end

    test "warehouse in the header is copied to lines; per-line mode shows a column", %{
      conn: conn,
      order: order,
      warehouses: %{north: north}
    } do
      {:ok, view, _html} = open(conn, order)
      refute has_element?(view, "select[name='order[lines][0][warehouse_id]']")

      view |> form(@form, order: %{warehouse_id: north.id}) |> render_submit()
      assert [%{warehouse_id: warehouse_id}] = reload(order).lines
      assert warehouse_id == north.id

      view |> form(@form, order: %{warehouse_mode: "lines"}) |> render_change()
      assert has_element?(view, "select[name='order[lines][0][warehouse_id]']")
      refute has_element?(view, "select[name='order[warehouse_id]']")
    end
  end

  describe "2. grid editing" do
    test "add, Enter on the last row, remove and undo", %{conn: conn, order: order} do
      {:ok, view, _html} = open(conn, order)

      view |> element("#line-items-lines-add") |> render_click()
      assert has_element?(view, "#line-items-lines-row-1")

      view
      |> element("#line-items-lines-row-0 input[data-col=quantity]")
      |> render_keydown(%{"key" => "Enter"})

      refute has_element?(view, "#line-items-lines-row-2")

      view
      |> element("#line-items-lines-row-1 input[data-col=quantity]")
      |> render_keydown(%{"key" => "Enter"})

      assert has_element?(view, "#line-items-lines-row-2")

      view |> element("#line-items-lines-remove-0") |> render_click()
      refute cell?(view, 0, :amount, "2850.00")

      view |> element("#line-items-lines-undo") |> render_click()
      assert cell?(view, 0, :amount, "2850.00")
      assert has_element?(view, "#line-items-lines-row-2")
    end

    test "bulk edit sets a value on selected lines and deletes them", %{
      conn: conn,
      order: order
    } do
      {:ok, view, _html} = open(conn, order)
      view |> element("#line-items-lines-add") |> render_click()

      view |> element("#line-items-lines-select-0") |> render_click()
      assert has_element?(view, "#line-items-lines-bulk", "1 selected")

      view
      |> element("#line-items-lines-bulk input[name='ash_sdui_bulk[lines][discount]']")
      |> render_change(%{"ash_sdui_bulk" => %{"lines" => %{"discount" => "10"}}})

      assert value?(view, "order[lines][0][discount]", "10")
      assert value?(view, "order[lines][1][discount]", "0")
      assert cell?(view, 0, :amount, "2700.00")

      view |> element("#line-items-lines-bulk-delete") |> render_click()
      refute has_element?(view, "#line-items-lines-row-1")
    end

    test "pasting TSV rows adds lines and reports rows it could not match", %{
      conn: conn,
      order: order
    } do
      {:ok, view, _html} = open(conn, order)

      view
      |> element("#line-items-lines-paste")
      |> render_change(%{"ash_sdui_paste" => %{"lines" => "K-200\t2\nK-999\t1\n"}})

      assert has_element?(view, "#line-items-lines-row-1")
      assert cell?(view, 1, :amount, "9200.00")
      assert has_element?(view, "[role=alert]", "Row 2: sku K-999 not found")

      view |> form(@form) |> render_submit()
      assert length(reload(order).lines) == 2
    end
  end

  describe "2b. grid keyboard" do
    test "pasting onto a cell spreads rows and columns and undo reverts it", %{
      conn: conn,
      order: order
    } do
      {:ok, view, _html} = open(conn, order)
      assert value?(view, "order[lines][0][quantity]", "3")

      view
      |> element("#line-items-lines")
      |> render_hook("line_items_paste_cells", %{
        "line_items" => "lines",
        "index" => "0",
        "col" => "quantity",
        "text" => "4\t1000\n5\t2000\n"
      })

      assert value?(view, "order[lines][0][quantity]", "4")
      assert value?(view, "order[lines][0][price]", "1000")
      assert value?(view, "order[lines][1][quantity]", "5")
      assert value?(view, "order[lines][1][price]", "2000")

      view |> element("#line-items-lines-undo") |> render_click()

      assert value?(view, "order[lines][0][quantity]", "3")
      refute has_element?(view, "#line-items-lines-row-1")
    end

    test "undo reverts a cell edit, one step per cell", %{conn: conn, order: order} do
      {:ok, view, _html} = open(conn, order)
      target = %{"_target" => ["order", "lines", "0", "quantity"]}

      view |> form(@form, order: %{lines: %{"0" => %{quantity: "4"}}}) |> render_change(target)
      view |> form(@form, order: %{lines: %{"0" => %{quantity: "45"}}}) |> render_change(target)

      view
      |> form(@form, order: %{lines: %{"0" => %{discount: "7"}}})
      |> render_change(%{"_target" => ["order", "lines", "0", "discount"]})

      view |> element("#line-items-lines-undo") |> render_click()
      assert value?(view, "order[lines][0][discount]", "5")
      assert value?(view, "order[lines][0][quantity]", "45")

      view |> element("#line-items-lines-undo") |> render_click()
      assert value?(view, "order[lines][0][quantity]", "3")
      refute has_element?(view, "#line-items-lines-undo")
    end
  end

  test "3. the item picker shows stock", %{conn: conn, order: order} do
    {:ok, view, _html} = open(conn, order)

    assert has_element?(
             view,
             "select[name='order[lines][0][item_id]'] option",
             "K-200 Desk · 4600 · stock 3"
           )
  end

  test "4. payment plan subtable saves with the order", %{conn: conn, order: order} do
    {:ok, view, _html} = open(conn, order)

    view |> element("#line-items-payment_plan-add") |> render_click()

    view
    |> form(@form,
      order: %{
        payment_plan: %{
          "0" => %{due_date: "2026-12-01", amount: "1500", kind: "cash"}
        }
      }
    )
    |> render_change()

    assert has_element?(view, "#line-items-payment_plan-totals td[data-col=amount]", "1500.00")

    view |> form(@form) |> render_submit()

    assert [%PaymentPlanRow{amount: amount, kind: :cash}] = reload(order).payment_plan
    assert Decimal.equal?(amount, 1500)
  end

  describe "5. stage and state actions" do
    test "advance stage collects the stage, shows action errors, then runs as the actor", %{
      conn: conn,
      order: order
    } do
      {:ok, view, _html} = open(conn, order)

      click_intent(view, "Advance stage")
      assert has_element?(view, "[data-testid=intent-dialog] select[name='intent[stage]']")

      view |> form("#intent-dialog-advance_stage", intent: %{stage: "in_work"}) |> render_submit()

      assert has_element?(
               view,
               "[data-testid=intent-dialog] [role=alert]",
               "Fill in: Project, Shipment date"
             )

      view |> element("[data-testid=intent-dialog] button", "Cancel") |> render_click()
      refute has_element?(view, "[data-testid=intent-dialog]")

      view
      |> form(@form, order: %{project: "Office", ship_date: "2026-12-20"})
      |> render_submit()

      click_intent(view, "Advance stage")
      view |> form("#intent-dialog-advance_stage", intent: %{stage: "in_work"}) |> render_submit()

      assert has_element?(view, "[data-testid=flash-info]", "Advance stage: done.")
      assert %{stage: :in_work, updated_by: "Ivanov"} = reload(order)
    end

    test "confirm asks first; cancel requires a reason", %{conn: conn, order: order} do
      {:ok, view, _html} = open(conn, order)

      click_intent(view, "Confirm order")

      assert has_element?(
               view,
               "[data-testid=intent-dialog]",
               "Confirm the order for the customer?"
             )

      assert reload(order).status == :draft

      view |> form("#intent-dialog-confirm") |> render_submit()
      assert reload(order).status == :confirmed
      refute has_element?(view, "[data-testid=intent-bar] button", "Confirm order")

      click_intent(view, "Cancel order")
      view |> form("#intent-dialog-cancel", intent: %{reason: ""}) |> render_submit()
      assert has_element?(view, "[data-testid=intent-dialog]")
      assert reload(order).status == :confirmed

      view
      |> form("#intent-dialog-cancel", intent: %{reason: "Customer withdrew"})
      |> render_submit()

      assert %{status: :cancelled, cancel_reason: "Customer withdrew"} = reload(order)

      assert has_element?(
               view,
               "[data-intent-reason=cancel][data-tip='The order is already cancelled'] button[disabled]",
               "Cancel order"
             )
    end

    test "at stage To ship advance is disabled with its reason and refused on the server", %{
      conn: conn,
      order: order
    } do
      set_stage(order, :to_ship)
      {:ok, view, _html} = open(conn, order)

      assert has_element?(
               view,
               "[data-intent-reason=advance_stage][data-tip='The order is already at stage To ship'] button[disabled]"
             )

      render_click(view, "intent", %{"intent" => "advance_stage", "id" => order.id})

      assert has_element?(
               view,
               "[data-testid=flash-error]",
               "The order is already at stage To ship"
             )

      refute has_element?(view, "[data-testid=intent-dialog]")
    end
  end

  describe "6. stage rules and rights" do
    test "project and shipment date are required from stage In work", %{
      conn: conn,
      order: order
    } do
      {:ok, view, _html} = open(conn, order)
      refute has_element?(view, "legend", "Project *")

      set_stage(order, :in_work)
      {:ok, view, _html} = open(conn, order)
      assert has_element?(view, "legend", "Project *")
      assert has_element?(view, "legend", "Shipment date *")
    end

    test "stage To ship locks the header and the grid, and the server rejects saves", %{
      conn: conn,
      order: order
    } do
      set_stage(order, :to_ship)
      {:ok, view, _html} = open(conn, order)

      assert has_element?(
               view,
               "input[name='order[customer]'][readonly][title='Stage To ship: the order is locked']"
             )

      assert has_element?(view, "[data-testid=line-items-lines-locked]")
      refute has_element?(view, "#line-items-lines-add")
      assert has_element?(view, "input[name='order[lines][0][quantity]'][readonly]")

      view |> form(@form) |> render_submit()

      assert has_element?(
               view,
               "[data-testid=form-error]",
               "At stage To ship the order cannot be changed"
             )
    end

    test "price is read-only without the price right and the server enforces it", %{
      conn: conn,
      order: order
    } do
      {:ok, view, _html} = open(conn, order, "ivanov")
      refute has_element?(view, "input[name='order[lines][0][price]'][readonly]")

      {:ok, view, _html} = open(conn, order, "petrov")

      assert has_element?(
               view,
               "input[name='order[lines][0][price]'][readonly][title='No right to change prices in documents']"
             )

      view
      |> form(@form, order: %{lines: %{"0" => %{price: "900"}}})
      |> render_submit()

      assert has_element?(
               view,
               "#line-items-lines-row-0 p",
               "No right to change prices in documents"
             )

      assert [%OrderLine{price: price}] = reload(order).lines
      assert Decimal.equal?(price, 1000)
    end
  end

  describe "7. concurrent editing" do
    test "a stale version is rejected with who changed it", %{conn: conn, order: order} do
      {:ok, view, _html} = open(conn, order)

      order
      |> Ash.Changeset.for_update(:update, %{customer: "Globex"}, actor: Manager.get("petrov"))
      |> Ash.update!()

      view |> form(@form, order: %{customer: "Acme Ltd"}) |> render_submit()

      assert view |> element("[data-testid=form-error]") |> render() =~
               ~r/Changed by Petrov at \d{4}-\d\d-\d\d \d\d:\d\d: reload the form/

      assert has_element?(
               view,
               "[data-testid=runtime-banner]",
               "Not saved. Check the highlighted fields."
             )

      refute render(view) =~ "validation_error"

      assert reload(order).customer == "Globex"
    end

    test "presence shows who else has the document open", %{conn: conn, order: order} do
      {:ok, ivanov, _html} = open(conn, order, "ivanov")
      {:ok, petrov, _html} = open(conn, order, "petrov")

      assert eventually(fn ->
               has_element?(petrov, "[data-testid=presence-banner]", "Ivanov") and
                 has_element?(ivanov, "[data-testid=presence-banner]", "Petrov")
             end)
    end
  end

  defp set_stage(order, stage) do
    order
    |> Ash.Changeset.for_update(:update, %{project: "Office", ship_date: ~D[2026-12-20]},
      actor: Manager.get("ivanov")
    )
    |> Ash.Changeset.force_change_attribute(:stage, stage)
    |> Ash.update!()
  end

  defp eventually(fun, attempts \\ 50) do
    cond do
      fun.() -> true
      attempts == 0 -> false
      true -> Process.sleep(20) && eventually(fun, attempts - 1)
    end
  end
end
