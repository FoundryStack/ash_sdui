defmodule AshSDUI.ListArchivedTest do
  # FR-DS-37: `ui_query :default, archived: [read_action: ...]` gives a list of an archival
  # resource a show-archived toggle: off, the primary read leaves archived rows out; on
  # (`?archived=true`), the list reads through `read_action` and archived rows are muted.
  use ExUnit.Case, async: false

  alias AshSDUI.Query
  alias AshSDUI.ScreenTest
  alias AshSDUI.ScreenTest.Buttons
  alias AshSDUI.TestFixtures.ArchivalDomain
  alias AshSDUI.TestFixtures.ArchivalNote

  defmodule NoteUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.ArchivalNote)
      ui_field(:title)
      ui_query(:default, search: [:title], archived: [read_action: :read_with_archived])
    end
  end

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/arch" do
      ash_sdui_routes(AshSDUI.TestFixtures.ArchivalDomain,
        ui: %{AshSDUI.TestFixtures.ArchivalNote => AshSDUI.ListArchivedTest.NoteUI}
      )
    end
  end

  setup do
    AshSDUI.TestHelper.reset_ets([ArchivalNote])

    for {title, archived_at} <- [{"Kept", nil}, {"Gone", DateTime.utc_now()}] do
      Ash.create!(ArchivalNote, %{title: title, archived_at: archived_at}, domain: ArchivalDomain)
    end

    :ok
  end

  defp titles(socket), do: socket.assigns.records |> Enum.map(& &1.title) |> Enum.sort()

  test "off, archived rows are left out; the toggle patches the URL to show them" do
    {live_view, socket} = ScreenTest.visit(Router, "/arch/archival_notes")

    assert titles(socket) == ["Kept"]

    assert %{attrs: %{"aria-pressed" => "false"}} =
             Buttons.find(ScreenTest.render(live_view, socket), "archived.toggle")

    {:ok, socket} = Buttons.press(live_view, socket, "archived.toggle")
    assert {:live, :patch, %{to: "/arch/archival_notes?archived=true"}} = socket.redirected
  end

  test "on, the list reads through read_action, archived rows are muted, search keeps it" do
    {live_view, socket} = ScreenTest.visit(Router, "/arch/archival_notes?archived=true")
    html = ScreenTest.render(live_view, socket)

    assert titles(socket) == ["Gone", "Kept"]
    assert [_one] = Regex.scan(~r/data-archived="true"/, html)
    assert %{attrs: %{"aria-pressed" => "true"}} = Buttons.find(html, "archived.toggle")

    query = Query.update(socket.assigns.ash_sdui_view.state.query, :search, %{"search" => "Go"})
    assert Query.merge_path("/arch/archival_notes", query) =~ "archived=true"

    assert Query.merge_path("/arch/archival_notes", Query.toggle_archived(query)) ==
             "/arch/archival_notes?search=Go"
  end

  test "a query without an archived schema ignores the param and draws no toggle" do
    query = Query.from_params(%{"archived" => "true"}, %{name: :default})

    refute query.show_archived?
    assert Query.read_action(query, :read) == :read
    assert Query.toggle_archived(query) == query
  end

  test "a misspelt read_action fails to compile" do
    stderr =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        Code.compile_string("""
        defmodule AshSDUI.ListArchivedTest.BadUI#{System.unique_integer([:positive])} do
          use AshSDUI.Resource.Standalone

          sdui do
            for_resource(AshSDUI.TestFixtures.ArchivalNote)
            ui_query(:default, archived: [read_action: :read_all])
          end
        end
        """)
      end)

    assert stderr =~ "`:read_all` is not defined"
  end
end
