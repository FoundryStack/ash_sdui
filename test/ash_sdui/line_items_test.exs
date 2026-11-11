defmodule AshSDUI.LineItemsTest do
  use ExUnit.Case, async: false

  import Phoenix.LiveViewTest

  alias AshSDUI.Components.LineItems
  alias AshSDUI.LiveResource.LineItemsEvents
  alias AshSDUI.TestFixtures.{Ticket, TicketLive}

  @items %{"line_items" => "items"}

  setup do
    ticket =
      Ticket
      |> Ash.create!(%{title: "Printer"})
      |> Ash.update!(%{items: [%{sku: "A-1", qty: 2, note: "x"}, %{sku: "B-2", qty: 3}]})

    {:ok, ticket: ticket, socket: TicketLive.open(ticket)}
  end

  defp event(socket, name, params \\ %{}),
    do: TicketLive.event(socket, name, Map.merge(@items, params))

  defp rows(socket), do: LineItems.child_forms(socket.assigns.form.source, :items)

  defp values(socket, field),
    do: Enum.map(rows(socket), &(&1 |> AshPhoenix.Form.value(field) |> to_string()))

  defp row_params(socket) do
    socket
    |> rows()
    |> Enum.with_index()
    |> Map.new(fn {row, index} ->
      {to_string(index),
       Map.new(
         [:id, :sku, :qty, :note],
         &{to_string(&1), to_string(AshPhoenix.Form.value(row, &1))}
       )}
    end)
  end

  defp nested_form(socket),
    do: Enum.find(socket.assigns.ash_sdui_view.nested_forms, &(&1.name == :items))

  defp html(socket) do
    render_component(&LineItems.render/1, %{
      form: socket.assigns.form,
      nested_form: nested_form(socket),
      context: socket.assigns.ash_sdui_context,
      line_items_state: socket.assigns[:ash_sdui_line_items] || %{}
    })
  end

  describe "component" do
    test "renders rows, cells, computed columns and totals", %{socket: socket} do
      html = html(socket)

      assert html =~ ~s(id="line-items-items")
      assert html =~ ~s(data-line-items="items")
      assert html =~ ~s(id="line-items-items-row-1")
      assert html =~ ~s(name="ticket[items][0][sku]")
      assert html =~ ~s(data-col="qty")
      assert html =~ ~s(id="line-items-items-add")
      assert html =~ "Double"

      assert html =~ ~r/<td[^>]*data-col="qty"[^>]*>\s*5\.00\s*</
      assert html =~ ~r/<td[^>]*data-col="double"[^>]*>\s*10\.00\s*</
    end

    test "a line-level rule makes every cell read-only with its reason", %{ticket: ticket} do
      socket = ticket |> Ash.update!(%{}, action: :close) |> TicketLive.open()

      assert {false, "The ticket is closed", columns} =
               LineItems.columns(nested_form(socket), socket.assigns.form.source, nil)

      assert Enum.all?(columns, & &1.readonly?)

      html = html(socket)
      assert html =~ "The ticket is closed"
      refute html =~ ~s(id="line-items-items-add")
    end

    test "cell_fields keeps read-only columns and applies row rules", %{socket: socket} do
      {true, nil, columns} =
        LineItems.columns(nested_form(socket), socket.assigns.form.source, nil)

      scope = %{
        form: socket.assigns.form.source,
        parent: socket.assigns.form.source,
        context: nil
      }

      assert socket
             |> rows()
             |> hd()
             |> then(&LineItems.cell_fields(columns, &1, scope))
             |> Enum.map(& &1.name) ==
               [:sku, :qty, :note]
    end
  end

  describe "events" do
    test "add appends a row and Enter adds one only on the last row", %{socket: socket} do
      socket = event(socket, "line_items_add")
      assert length(rows(socket)) == 3

      socket = event(socket, "line_items_key", %{"key" => "Enter", "index" => "0"})
      assert length(rows(socket)) == 3

      socket = event(socket, "line_items_key", %{"key" => "Enter", "index" => "2"})
      assert length(rows(socket)) == 4
    end

    test "remove and undo restore the row in place", %{socket: socket} do
      socket = event(socket, "line_items_remove", %{"index" => "0"})
      assert values(socket, :sku) == ["B-2"]

      socket = event(socket, "line_items_undo")
      assert values(socket, :sku) == ["A-1", "B-2"]
    end

    test "select, bulk edit and bulk delete act on selected rows", %{socket: socket} do
      socket = event(socket, "line_items_select", %{"index" => "1"})
      assert html(socket) =~ "1 selected"

      socket =
        TicketLive.event(socket, "line_items_bulk", %{
          "ash_sdui_bulk" => %{"items" => %{"note" => "urgent"}}
        })

      assert values(socket, :note) == ["x", "urgent"]

      socket = event(socket, "line_items_bulk_delete")
      assert values(socket, :sku) == ["A-1"]

      socket = event(socket, "line_items_undo")
      assert values(socket, :sku) == ["A-1", "B-2"]
    end

    test "paste adds a row per line", %{socket: socket} do
      socket =
        TicketLive.event(socket, "line_items_paste", %{
          "ash_sdui_paste" => %{"items" => "C-3\t4\nD-4\t5\n"}
        })

      assert values(socket, :sku) == ["A-1", "B-2", "C-3", "D-4"]
      assert values(socket, :qty) == ["2", "3", "4", "5"]
    end

    test "paste onto a cell spreads across columns and rows, and undo reverts it", %{
      socket: socket
    } do
      socket =
        event(socket, "line_items_paste_cells", %{
          "index" => "1",
          "col" => "qty",
          "text" => "7\tnew\n8\tmore\n"
        })

      assert values(socket, :sku) == ["A-1", "B-2", ""]
      assert values(socket, :qty) == ["2", "7", "8"]
      assert values(socket, :note) == ["x", "new", "more"]

      socket = event(socket, "line_items_undo")
      assert values(socket, :qty) == ["2", "3"]
      assert values(socket, :note) == ["x", ""]
    end

    test "paste onto an unknown column or a locked grid changes nothing", %{
      ticket: ticket,
      socket: socket
    } do
      params = %{"index" => "0", "col" => "missing", "text" => "1\t2"}
      assert values(event(socket, "line_items_paste_cells", params), :qty) == ["2", "3"]

      locked = ticket |> Ash.update!(%{}, action: :close) |> TicketLive.open()
      params = %{"index" => "0", "col" => "qty", "text" => "9"}
      assert values(event(locked, "line_items_paste_cells", params), :qty) == ["2", "3"]
    end

    test "validate records one undo step per edited cell", %{socket: socket} do
      change = fn socket, index, key, value ->
        rows = Map.update!(row_params(socket), index, &Map.put(&1, key, value))

        TicketLive.event(socket, "validate", %{
          "_target" => ["ticket", "items", index, key],
          "ticket" => %{"items" => rows}
        })
      end

      socket =
        socket
        |> change.("0", "qty", "4")
        |> change.("0", "qty", "45")
        |> change.("1", "note", "n")

      socket = event(socket, "line_items_undo")
      assert values(socket, :qty) == ["45", "3"]
      assert values(socket, :note) == ["x", ""]

      socket = event(socket, "line_items_undo")
      assert values(socket, :qty) == ["2", "3"]
    end

    test "events for unknown line items are ignored", %{socket: socket} do
      assert LineItemsEvents.handle("line_items_add", %{"line_items" => "nope"}, socket) == socket
      assert LineItemsEvents.handle("line_items_add", %{}, socket) == socket
      assert LineItemsEvents.track_edit(socket, %{"_target" => ["ticket", "title"]}) == socket
    end
  end
end
