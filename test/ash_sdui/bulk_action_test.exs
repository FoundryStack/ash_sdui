defmodule AshSDUI.BulkActionTest do
  # protects: a bulk action runs over the selection under the actor's policies, and its
  # summary names every refused row by name with its reason (FR-DS-54, RESHER change 270).
  use ExUnit.Case, async: false

  alias AshSDUI.TestFixtures.Secure.Actor
  alias AshSDUI.TestFixtures.Secure.Note

  defmodule NoteUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.Secure.Note)
      view(:index, recipe: :collection, read_action: :read, title: "Notes")
      ui_field(:title, label: "Title", index?: true)

      ui_bulk_action(:archive,
        action: :archive,
        label: "Archive",
        confirm: "Archive the selected notes?"
      )

      ui_bulk_action(:remove, action: :destroy, label: "Remove", style: :destructive)
    end
  end

  defmodule NotesLive do
    use AshSDUI.LiveResource, ui: NoteUI, view: :index, domain: AshSDUI.TestFixtures.Secure.Domain
  end

  @admin %Actor{id: "admin-1", company_id: "c1", role: :admin}

  setup do
    AshSDUI.TestHelper.stop_ets(Note)
    :ok
  end

  defp seed(tenant, title),
    do: Ash.create!(Note, %{title: title}, tenant: tenant, authorize?: false)

  defp reload(note) do
    Ash.get!(Note, note.id, tenant: note.company_id, authorize?: false, error?: false)
  rescue
    _ -> nil
  end

  defp html(rendered), do: rendered |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()

  defp mount_with_selection(actor, tenant, notes) do
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, flash: %{}}}

    {:ok, socket} =
      NotesLive.mount(%{}, %{"actor" => actor, "tenant" => tenant}, socket)

    Enum.reduce(notes, socket, fn note, socket ->
      {:noreply, socket} =
        NotesLive.handle_event("select", %{"operation" => "add", "id" => note.id}, socket)

      socket
    end)
  end

  test "the bulk bar renders the declared actions only while records are selected" do
    note = seed("c1", "One")
    socket = mount_with_selection(@admin, "c1", [])

    refute html(AshSDUI.LiveResource.render_resource(socket.assigns)) =~ "bulk-action"

    output =
      @admin
      |> mount_with_selection("c1", [note])
      |> Map.get(:assigns)
      |> AshSDUI.LiveResource.render_resource()
      |> html()

    assert output =~ ~s(phx-click="bulk_action")
    assert output =~ ~s(phx-value-name="archive")
    assert output =~ ~s(data-confirm="Archive the selected notes?")
    assert output =~ ~s(data-confirm="Apply Remove to the selected records?")
  end

  test "an update action runs over the selection, reports the summary and clears it" do
    one = seed("c1", "One")
    two = seed("c1", "Two")
    socket = mount_with_selection(@admin, "c1", [one, two])

    assert {:noreply, socket} =
             NotesLive.handle_event("bulk_action", %{"name" => "archive"}, socket)

    assert reload(one).archived
    assert reload(two).archived

    assert socket.assigns.ash_sdui_bulk_result == %{
             action: :archive,
             ok: 2,
             failed: 0,
             reasons: [],
             refused: []
           }

    assert socket.assigns.flash["info"] == "Archive: 2 records succeeded."
    assert socket.assigns.ash_sdui_state.selected == []
  end

  test "a destroy action removes the selected records" do
    one = seed("c1", "One")
    keep = seed("c1", "Keep")
    socket = mount_with_selection(@admin, "c1", [one])

    assert {:noreply, socket} =
             NotesLive.handle_event("bulk_action", %{"name" => "remove"}, socket)

    assert reload(one) == nil
    assert reload(keep)
    assert socket.assigns.ash_sdui_bulk_result.ok == 1
    assert Enum.map(socket.assigns.records, & &1.id) == [keep.id]
  end

  test "records a policy forbids fail with a reason and stay selected" do
    one = seed("c1", "One")
    locked = seed("c1", "Locked")
    socket = mount_with_selection(@admin, "c1", [one, locked])

    assert {:noreply, socket} =
             NotesLive.handle_event("bulk_action", %{"name" => "archive"}, socket)

    assert reload(one).archived
    refute reload(locked).archived

    assert socket.assigns.ash_sdui_bulk_result == %{
             action: :archive,
             ok: 1,
             failed: 1,
             reasons: ["You are not allowed to do that."],
             refused: [
               %{id: locked.id, name: "Locked", reason: "You are not allowed to do that."}
             ]
           }

    assert socket.assigns.flash["error"] ==
             "Archive: 1 succeeded, 1 failed: Locked: You are not allowed to do that."

    assert socket.assigns.ash_sdui_state.selected == [locked.id]
  end

  test "the summary names the first refused rows and counts the rest" do
    one = seed("c1", "One")
    locked = for _ <- 1..7, do: seed("c1", "Locked")
    socket = mount_with_selection(@admin, "c1", [one | locked])

    assert {:noreply, socket} =
             NotesLive.handle_event("bulk_action", %{"name" => "archive"}, socket)

    assert length(socket.assigns.ash_sdui_bulk_result.refused) == 7
    named = String.duplicate("Locked: You are not allowed to do that.; ", 5)

    assert socket.assigns.flash["error"] ==
             "Archive: 1 succeeded, 7 failed: " <> named <> "and 2 more"
  end

  test "a record of another tenant is never touched and counts as not found" do
    own = seed("c1", "Own")
    foreign = seed("c2", "Foreign")
    socket = mount_with_selection(@admin, "c1", [own, foreign])

    assert {:noreply, socket} =
             NotesLive.handle_event("bulk_action", %{"name" => "archive"}, socket)

    assert reload(own).archived
    refute reload(foreign).archived

    assert socket.assigns.ash_sdui_bulk_result == %{
             action: :archive,
             ok: 1,
             failed: 1,
             reasons: ["The record was not found."],
             refused: []
           }
  end

  test "an unknown bulk action name changes nothing" do
    one = seed("c1", "One")
    socket = mount_with_selection(@admin, "c1", [one])

    assert {:noreply, socket} = NotesLive.handle_event("bulk_action", %{"name" => "nope"}, socket)

    refute reload(one).archived
    assert socket.assigns.ash_sdui_state.selected == [one.id]
  end
end
