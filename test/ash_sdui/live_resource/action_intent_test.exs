defmodule AshSDUI.LiveResource.ActionIntentTest do
  use ExUnit.Case, async: false

  alias AshSDUI.TestFixtures.{Ticket, TicketLive}

  setup do
    {:ok, ticket: Ash.create!(Ticket, %{title: "Printer"})}
  end

  defp mount(ticket), do: TicketLive.open(ticket)
  defp event(socket, name, params), do: TicketLive.event(socket, name, params)

  defp intent(socket, name, ticket),
    do: event(socket, "intent", %{"intent" => name, "id" => ticket.id})

  defp dialog(socket), do: socket.assigns[:ash_sdui_intent_dialog]
  defp flash(socket, kind), do: Phoenix.Flash.get(socket.assigns.flash, kind)

  test "an intent with a confirmation opens a dialog and runs on submit", %{ticket: ticket} do
    socket = ticket |> mount() |> intent("close", ticket)

    assert %{label: "Close ticket", confirm: "Close it?", fields: [], errors: []} = dialog(socket)
    assert Ash.get!(Ticket, ticket.id).status == :open

    socket = event(socket, "intent_submit", %{})

    assert dialog(socket) == nil
    assert flash(socket, :info) == "Close ticket: done."
    assert Ash.get!(Ticket, ticket.id).status == :closed
  end

  test "an intent with arguments collects them and keeps errors in the dialog", %{
    ticket: ticket
  } do
    socket = ticket |> mount() |> intent("assign", ticket)

    assert %{confirm: nil, fields: [%{name: :person, required: true}]} = dialog(socket)

    socket = event(socket, "intent_validate", %{"intent" => %{"person" => "ann"}})
    assert dialog(socket).form.source.params == %{"person" => "ann"}

    socket = event(socket, "intent_submit", %{"intent" => %{"person" => ""}})
    assert %{form: form} = dialog(socket)
    assert form[:person].errors != []
    assert Ash.get!(Ticket, ticket.id).assignee == nil

    socket = event(socket, "intent_submit", %{"intent" => %{"person" => "ann"}})
    assert dialog(socket) == nil
    assert Ash.get!(Ticket, ticket.id).assignee == "ann"
  end

  test "dialog fields take required from an argument that shares an attribute's name", %{
    ticket: ticket
  } do
    socket = ticket |> mount() |> intent("relabel", ticket)
    fields = Map.new(dialog(socket).fields, &{&1.name, &1.required})

    assert fields == %{assignee: true, status: false}
  end

  # FR-DS-43: a generic action has arguments but no `accept` or `changes`.
  test "a generic action's arguments become dialog fields" do
    assert [%{name: :reason, required: true, input_source: :argument}] =
             AshSDUI.Form.action_fields(Ticket, :escalate)
  end

  test "a generic action intent collects its arguments and runs", %{ticket: ticket} do
    socket = ticket |> mount() |> intent("escalate", ticket)

    assert %{fields: [%{name: :reason}]} = dialog(socket)

    socket = event(socket, "intent_submit", %{"intent" => %{"reason" => ""}})
    assert dialog(socket).form[:reason].errors != []
    refute_received {:escalated, _}

    socket = event(socket, "intent_submit", %{"intent" => %{"reason" => "urgent"}})
    assert dialog(socket) == nil
    assert flash(socket, :info) == "Escalate: done."
    assert_received {:escalated, "urgent"}
  end

  test "cancel closes the dialog without running the action", %{ticket: ticket} do
    socket = ticket |> mount() |> intent("close", ticket) |> event("intent_cancel", %{})

    assert dialog(socket) == nil
    assert Ash.get!(Ticket, ticket.id).status == :open
  end

  test "an intent without arguments or confirmation runs straight away", %{ticket: ticket} do
    ticket = Ash.update!(ticket, %{}, action: :close)
    socket = ticket |> mount() |> intent("reopen", ticket)

    assert dialog(socket) == nil
    assert flash(socket, :info) == "Reopen: done."
    assert Ash.get!(Ticket, ticket.id).status == :open
  end

  test "an unavailable intent is refused with its reason", %{ticket: ticket} do
    ticket = Ash.update!(ticket, %{}, action: :close)
    socket = ticket |> mount() |> intent("close", ticket)

    assert dialog(socket) == nil
    assert flash(socket, :error) == "Already closed"
  end

  test "a hidden intent is refused too", %{ticket: ticket} do
    socket = ticket |> mount() |> intent("reopen", ticket)

    assert dialog(socket) == nil
    assert flash(socket, :error) == "Not available"
  end

  test "a stale version keeps the dialog open with the lock message", %{ticket: ticket} do
    socket = ticket |> mount() |> intent("close", ticket)

    ticket
    |> Ash.Changeset.for_update(:update, %{title: "Changed"})
    |> Ash.Changeset.force_change_attribute(:version, 2)
    |> Ash.update!()

    socket = event(socket, "intent_submit", %{})

    assert %{errors: ["Changed by someone else: reload the form"]} = dialog(socket)
    assert Ash.get!(Ticket, ticket.id).status == :open
  end
end
