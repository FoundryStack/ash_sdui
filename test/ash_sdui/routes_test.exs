defmodule AshSDUI.RoutesTest do
  # FR-DS-11..FR-DS-13: generic LiveView, router macro, and no-input actions.
  use ExUnit.Case, async: false

  alias AshSDUI.ResourceLive
  alias AshSDUI.Routes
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

  defp live_route(path) do
    %{phoenix_live_view: {live_view, action, _opts, _session}, path_params: params} =
      Phoenix.Router.route_info(Router, "GET", path, "localhost")

    {live_view, action, params}
  end

  defp socket(action),
    do: %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, flash: %{}, live_action: action}}

  defp mount(path) do
    {live_view, action, params} = live_route(path)
    {:ok, socket} = live_view.mount(params, %{}, socket(action))
    {live_view, socket}
  end

  test "slugs and paths follow the resource name" do
    assert Routes.slug(DerivedNote) == "derived_notes"
    assert Routes.base_path(DerivedNote) == "/derived_notes"
    assert Routes.screen_path("/admin/derived_notes", :edit) == "/admin/derived_notes/:id/edit"
  end

  test "every served resource gets index, new, show, and edit routes" do
    assert {live_view, :index, %{"ash_sdui_resource" => "derived_notes"}} =
             live_route("/admin/derived_notes")

    assert {^live_view, :new, _} = live_route("/admin/derived_notes/new")
    assert {^live_view, :show, %{"id" => "abc"}} = live_route("/admin/derived_notes/abc")
    assert {^live_view, :edit, %{"id" => "abc"}} = live_route("/admin/derived_notes/abc/edit")

    assert live_view.__ash_sdui_routes__().base == "/admin"
  end

  test "a unique screen is mounted before the generic routes" do
    assert {CustomTopicsLive, :index, _} = live_route("/admin/derived_topics")
    assert {live_view, :new, _} = live_route("/admin/derived_topics/new")
    refute live_view == CustomTopicsLive
  end

  test "the generic LiveView mounts a derived index with scoped intent paths" do
    {_live_view, socket} = mount("/admin/derived_authors")

    assert socket.assigns.ash_sdui_resource == AshSDUI.TestFixtures.DerivedAuthor
    assert socket.assigns.ash_sdui_view.mode == :index
    assert socket.assigns.page_title == "Derived authors"

    create = Enum.find(socket.assigns.ash_sdui_view.intents, &(&1.name == :create))
    assert create.target == {:navigate, "/admin/derived_authors/new"}
  end

  test "the ui: option merges a UI module over the derived declaration" do
    {_live_view, socket} = mount("/admin/derived_notes")

    assert socket.assigns.ash_sdui_ui == DerivedNoteUI
    refute Enum.any?(socket.assigns.ash_sdui_view.fields, &(&1.name == :pinned))
  end

  test "the generic LiveView mounts show for a record" do
    note = Ash.create!(DerivedNote, %{title: "Hello"}, domain: DerivedDomain)
    {_live_view, socket} = mount("/admin/derived_notes/#{note.id}")

    assert socket.assigns.ash_sdui_view.mode == :show
    assert socket.assigns.subject.id == note.id
  end

  test "excluded and unknown resources raise a 404 error" do
    {live_view, action, params} = live_route("/admin/derived_guardeds")
    assert_raise ResourceLive.NotFoundError, fn ->
      live_view.mount(params, %{}, socket(action))
    end

    assert_raise ResourceLive.NotFoundError, fn ->
      live_view.mount(%{"ash_sdui_resource" => "nope"}, %{}, socket(:index))
    end

    assert DerivedGuarded in Ash.Domain.Info.resources(DerivedDomain)
  end

  test "a row action intent runs on its record (FR-DS-13)" do
    note = Ash.create!(DerivedNote, %{title: "Pin me"}, domain: DerivedDomain)
    {live_view, socket} = mount("/admin/derived_notes")

    assert {:noreply, _socket} =
             live_view.handle_event("intent", %{"intent" => "pin", "id" => note.id}, socket)

    assert Ash.get!(DerivedNote, note.id, domain: DerivedDomain).pinned == true
  end
end
