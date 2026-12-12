defmodule AshSDUI.RoutesTest do
  # FR-DS-11..FR-DS-13 (revised): one shell route per call, unique LiveViews
  # before it, UI modules merged over derivation, and no-input actions in place.
  use ExUnit.Case, async: false

  alias AshSDUI.Routes
  alias AshSDUI.ScreenTest
  alias AshSDUI.Shell
  alias AshSDUI.TestFixtures.DerivedDomain
  alias AshSDUI.TestFixtures.DerivedGuarded
  alias AshSDUI.TestFixtures.DerivedNote
  alias AshSDUI.TestFixtures.DerivedNoteUI

  defmodule CustomTopicsLive do
    use AshSDUI.LiveResource, ui: AshSDUI.TestFixtures.DerivedTopic, view: :index
  end

  defmodule Router do
    use Phoenix.Router
    import Phoenix.LiveView.Router
    import AshSDUI.Routes

    scope "/admin" do
      ash_sdui_routes(AshSDUI.TestFixtures.DerivedDomain,
        except: [AshSDUI.TestFixtures.DerivedGuarded],
        ui: %{AshSDUI.TestFixtures.DerivedNote => AshSDUI.TestFixtures.DerivedNoteUI},
        live: [
          {AshSDUI.TestFixtures.DerivedTopic, :index, AshSDUI.RoutesTest.CustomTopicsLive}
        ]
      )
    end
  end

  setup do
    for resource <- Ash.Domain.Info.resources(DerivedDomain), do: Ash.DataLayer.Ets.stop(resource)
    :ok
  end

  test "slugs and paths follow the resource name" do
    assert Routes.slug(DerivedNote) == "derived_notes"
    assert Routes.base_path(DerivedNote) == "/derived_notes"
    assert Routes.screen_path("/admin/derived_notes", :edit) == "/admin/derived_notes/:id/edit"
  end

  test "every served path is answered by the same shell LiveView" do
    shell = ScreenTest.live_view_for(Router, "/admin/derived_notes")

    for path <- [
          "/admin/derived_notes/new",
          "/admin/derived_notes/abc",
          "/admin/derived_notes/abc/edit"
        ] do
      assert ScreenTest.live_view_for(Router, path) == shell
    end

    assert shell.__ash_sdui_routes__().base == "/admin"
  end

  test "a unique LiveView is mounted before the shell route" do
    assert ScreenTest.live_view_for(Router, "/admin/derived_topics") == CustomTopicsLive
    refute ScreenTest.live_view_for(Router, "/admin/derived_topics/new") == CustomTopicsLive
  end

  test "the shell mounts a derived index with scoped patch intents" do
    {_live_view, socket} = ScreenTest.visit(Router, "/admin/derived_authors")

    assert socket.assigns.ash_sdui_resource == AshSDUI.TestFixtures.DerivedAuthor
    assert socket.assigns.ash_sdui_view.mode == :index
    assert socket.assigns.page_title == "Derived authors"

    create = Enum.find(socket.assigns.ash_sdui_view.intents, &(&1.name == :create))
    assert create.target == {:patch, "/admin/derived_authors/new"}
  end

  test "the ui: option merges a UI module over the derived declaration" do
    {_live_view, socket} = ScreenTest.visit(Router, "/admin/derived_notes")

    assert socket.assigns.ash_sdui_ui == DerivedNoteUI
    refute Enum.any?(socket.assigns.ash_sdui_view.fields, &(&1.name == :pinned))
  end

  test "the shell shows a record" do
    note = Ash.create!(DerivedNote, %{title: "Hello"}, domain: DerivedDomain)
    {_live_view, socket} = ScreenTest.visit(Router, "/admin/derived_notes/#{note.id}")

    assert socket.assigns.ash_sdui_view.mode == :show
    assert socket.assigns.subject.id == note.id
  end

  test "excluded and unknown resources raise a 404 error" do
    assert_raise Shell.NotFoundError, fn ->
      ScreenTest.visit(Router, "/admin/derived_guardeds")
    end

    assert_raise Shell.NotFoundError, fn -> ScreenTest.visit(Router, "/admin/nope") end
    assert DerivedGuarded in Ash.Domain.Info.resources(DerivedDomain)
  end

  test "a row action intent runs on its record (FR-DS-13)" do
    note = Ash.create!(DerivedNote, %{title: "Pin me"}, domain: DerivedDomain)
    {live_view, socket} = ScreenTest.visit(Router, "/admin/derived_notes")

    assert {:noreply, _socket} =
             live_view.handle_event("intent", %{"intent" => "pin", "id" => note.id}, socket)

    assert Ash.get!(DerivedNote, note.id, domain: DerivedDomain).pinned == true
  end
end
