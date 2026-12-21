defmodule AshSDUI.Components.IntentDialogTest do
  use ExUnit.Case, async: false

  import Phoenix.LiveViewTest

  alias AshSDUI.Components.IntentDialog
  alias AshSDUI.TestFixtures.{Ticket, TicketLive}

  defp dialog(name, params \\ nil) do
    ticket = Ash.create!(Ticket, %{title: "Printer"})
    socket = TicketLive.open(ticket)
    socket = TicketLive.event(socket, "intent", %{"intent" => name, "id" => ticket.id})

    socket =
      if params, do: TicketLive.event(socket, "intent_submit", params), else: socket

    socket.assigns.ash_sdui_intent_dialog
  end

  test "renders nothing without a dialog" do
    refute render_component(&IntentDialog.render/1, %{dialog: nil}) =~ "intent-dialog"
  end

  test "renders the label, confirmation and actions" do
    html = render_component(&IntentDialog.render/1, %{dialog: dialog("close")})

    assert html =~ ~s(data-testid="intent-dialog")
    assert html =~ "Close ticket"
    assert html =~ "Close it?"
    assert html =~ ~s(id="intent-dialog-close")
    assert html =~ ~s(phx-submit="intent_submit")
    assert html =~ ~s(phx-submit="intent_cancel")
  end

  test "renders argument inputs, marks required ones and shows their errors" do
    html =
      render_component(&IntentDialog.render/1, %{
        dialog: dialog("assign", %{"intent" => %{"person" => ""}})
      })

    assert html =~ ~s(name="intent[person]")
    assert html =~ "Person *"
    assert html =~ "is required"
  end

  test "renders messages the fields do not show as alerts" do
    html =
      render_component(&IntentDialog.render/1, %{
        dialog: %{dialog("close") | errors: ["Changed by someone else: reload the form"]}
      })

    assert html =~ ~s(role="alert")
    assert html =~ "Changed by someone else: reload the form"
  end
end
