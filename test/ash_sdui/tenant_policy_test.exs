defmodule AshSDUI.TenantPolicyTest do
  use ExUnit.Case, async: false

  alias AshSDUI.Layout
  alias AshSDUI.Layout.Builder
  alias AshSDUI.TestFixtures.Secure.Actor
  alias AshSDUI.TestFixtures.Secure.Comment
  alias AshSDUI.TestFixtures.Secure.Domain
  alias AshSDUI.TestFixtures.Secure.LayoutNode
  alias AshSDUI.TestFixtures.Secure.Note
  alias AshSDUI.TestFixtures.Secure.NoteUI

  defmodule NotesLive do
    use AshSDUI.LiveResource, ui: NoteUI, view: :index, domain: Domain
  end

  @admin %Actor{id: "admin-1", company_id: "c1", role: :admin}
  @other_admin %Actor{id: "admin-2", company_id: "c2", role: :admin}

  setup do
    Enum.each([Note, Comment, LayoutNode], &Ash.DataLayer.Ets.stop/1)
    :ok
  end

  defp seed_note(tenant, attrs) do
    Ash.create!(Note, attrs, tenant: tenant, authorize?: false)
  end

  defp mount(live, actor, tenant, params \\ %{}) do
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, flash: %{}}}
    {:ok, socket} = live.mount(params, %{"actor" => actor, "tenant" => tenant}, socket)
    socket
  end

  describe "delete event" do
    test "destroys the record with the screen's actor and tenant" do
      note = seed_note("c1", %{title: "Doomed"})
      socket = mount(NotesLive, @admin, "c1")

      assert {:noreply, socket} = NotesLive.handle_event("delete", %{"id" => note.id}, socket)

      assert socket.assigns.flash["info"] == "Deleted."
      assert Ash.read!(Note, tenant: "c1", authorize?: false) == []
    end
  end

  describe "layout persistence" do
    test "save, publish and fetch run with the given actor and tenant" do
      root = Builder.node("Root@v1", children: [Builder.node("Child@v1")])
      opts = [node_resource: LayoutNode, actor: @admin, tenant: "c1"]

      assert {:ok, records} = Layout.save("tenant-home", root, opts)
      assert length(records) == 2
      assert {:ok, _records} = Layout.save("tenant-home", root, opts)
      assert {:ok, _published} = Layout.publish("tenant-home", opts)

      assert {:ok, layout} = Layout.fetch("tenant-home", [source: :stored] ++ opts)
      assert layout.root.component == "Root@v1"

      assert {:error, :not_found} =
               Layout.fetch("tenant-home",
                 source: :stored,
                 node_resource: LayoutNode,
                 actor: @other_admin,
                 tenant: "c2"
               )
    end
  end
end
