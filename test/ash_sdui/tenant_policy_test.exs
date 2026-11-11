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

  import ExUnit.CaptureLog

  defmodule NotesLive do
    use AshSDUI.LiveResource, ui: NoteUI, view: :index, domain: Domain
  end

  defmodule NewNoteLive do
    use AshSDUI.LiveResource, ui: NoteUI, view: :new, domain: Domain
  end

  defmodule NoteFeedLive do
    use AshSDUI.LiveResource,
      ui: AshSDUI.TestFixtures.Secure.NoteFeedUI,
      view: :index,
      domain: Domain,
      pubsub_server: AshSDUI.TenantPolicyTest.PubSub
  end

  defmodule NoteLive do
    use AshSDUI.LiveResource, ui: NoteUI, view: :show, domain: Domain
  end

  @admin %Actor{id: "admin-1", company_id: "c1", role: :admin}
  @member %Actor{id: "member-1", company_id: "c1", role: :member}
  @other_admin %Actor{id: "admin-2", company_id: "c2", role: :admin}

  setup do
    Enum.each([Note, Comment, LayoutNode], &stop_table/1)
    :ok
  end

  defp stop_table(resource) do
    if pid = Process.whereis(Module.concat(resource, Ash.DataLayer.Ets.TableManager)) do
      ref = Process.monitor(pid)
      Ash.DataLayer.Ets.stop(resource)

      receive do
        {:DOWN, ^ref, :process, ^pid, _reason} -> :ok
      end
    end
  end

  defp seed_note(tenant, attrs) do
    Ash.create!(Note, attrs, tenant: tenant, authorize?: false)
  end

  defp html(rendered) do
    rendered
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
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

  describe "create form" do
    test "mounts without declared bindings" do
      socket = mount(NewNoteLive, @admin, "c1")

      refute Map.has_key?(socket.assigns, :ash_sdui_error)
      assert socket.assigns.form
    end
  end

  describe "error display" do
    test "a forbidden save shows a plain form-level message" do
      socket = mount(NewNoteLive, @member, "c1")

      assert {:noreply, socket} =
               NewNoteLive.handle_event("save", %{"note" => %{"title" => "Nope"}}, socket)

      output = html(AshSDUI.LiveResource.render_resource(socket.assigns))

      assert output =~ "You are not allowed to do that."
      refute output =~ "Ash.Error"
    end

    test "a failed mount shows a plain message and logs the detail" do
      log =
        capture_log(fn ->
          socket = mount(NoteLive, @admin, "c1", %{"id" => Ash.UUID.generate()})
          output = html(AshSDUI.LiveResource.render_resource(socket.assigns))

          assert output =~ "This page could not be loaded."
          refute output =~ "Ash.Error"
        end)

      assert log =~ "Ash.Error"
    end
  end

  describe "field values" do
    test "index loads calculations and aggregates and hides forbidden fields" do
      note = seed_note("c1", %{title: "Roadmap", secret: "s3cret-plan"})

      for body <- ["one", "two"] do
        Ash.create!(Comment, %{body: body, note_id: note.id}, tenant: "c1", authorize?: false)
      end

      socket = mount(NotesLive, @member, "c1")
      output = html(AshSDUI.LiveResource.render_resource(socket.assigns))

      assert output =~ "Roadmap"
      assert output =~ "<span>7</span>"
      assert output =~ "<span>2</span>"
      assert output =~ "Hidden"
      refute output =~ "s3cret-plan"
    end
  end

  describe "read action" do
    test "index and show read through the view's read_action" do
      seed_note("c1", %{title: "Live note"})
      archived = seed_note("c1", %{title: "Archived note", archived: true})

      socket = mount(NotesLive, @admin, "c1")
      assert Enum.map(socket.assigns.records, & &1.title) == ["Live note"]

      capture_log(fn ->
        socket = mount(NoteLive, @admin, "c1", %{"id" => archived.id})
        assert socket.assigns.ash_sdui_error
      end)
    end
  end

  describe "live bindings" do
    test "a binding without event: matches only messages named after it" do
      binding = AshSDUI.Binding.resolve(%{name: :activity, source: {:pubsub, "activity", []}})

      assert AshSDUI.Binding.subscription_match?(binding, {:ash_sdui_event, :activity, %{}})
      refute AshSDUI.Binding.subscription_match?(binding, {:ash_sdui_event, :other, %{}})
      refute AshSDUI.Binding.subscription_match?(binding, {:unrelated, %{id: 1}})
      refute AshSDUI.Binding.subscription_match?(binding, %{id: 1, title: "raw"})
    end

    test "a pubsub topic can carry the tenant" do
      source = {:pubsub, "notes:{tenant}", source: {:resource, Note}}
      fun_source = {:pubsub, &"notes:#{&1.tenant}:fn", source: {:resource, Note}}

      assert AshSDUI.Binding.resolve(%{name: :notes, source: source}, %{tenant: "c1"}).subscription.topic ==
               "notes:c1"

      assert AshSDUI.Binding.resolve(%{name: :notes, source: source}, %{}).subscription.topic ==
               nil

      assert AshSDUI.Binding.resolve(%{name: :notes, source: fun_source}, %{tenant: "c2"}).subscription.topic ==
               "notes:c2:fn"
    end

    test "resource updates are re-read through Ash with the screen's actor and tenant" do
      Application.ensure_all_started(:phoenix_pubsub)
      start_supervised!({Phoenix.PubSub, name: AshSDUI.TenantPolicyTest.PubSub})
      note = seed_note("c1", %{title: "Original", secret: "s3cret"})
      foreign = seed_note("c2", %{title: "Other company"})

      socket = mount(NoteFeedLive, @member, "c1")
      assert [%{title: "Original"}] = socket.assigns.records
      assert [%{topic: "notes:c1"}] = socket.assigns.ash_sdui_subscription_specs

      Ash.update!(note, %{title: "Renamed"}, tenant: "c1", authorize?: false)

      forged = %{operation: :merge, item: %{id: note.id, title: "Forged", secret: "leaked"}}

      assert {:noreply, socket} =
               NoteFeedLive.handle_info({:ash_sdui_event, :note_changed, forged}, socket)

      assert [record] = socket.assigns.records
      assert record.title == "Renamed"
      assert %Ash.ForbiddenField{} = record.secret

      foreign_update = %{operation: :merge, item: %{id: foreign.id, title: "Other company"}}

      assert {:noreply, socket} =
               NoteFeedLive.handle_info({:ash_sdui_event, :note_changed, foreign_update}, socket)

      assert Enum.map(socket.assigns.records, & &1.id) == [note.id]
    end
  end
end
