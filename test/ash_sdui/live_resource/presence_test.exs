defmodule AshSDUI.LiveResource.PresenceTest do
  use ExUnit.Case, async: false

  alias AshSDUI.LiveResource.Presence
  alias AshSDUI.TestFixtures.Ticket

  defmodule TestPresence do
    use Phoenix.Presence, otp_app: :ash_sdui, pubsub_server: AshSDUI.PresenceTestPubSub
  end

  @subject %{id: "t-1"}

  setup do
    {:ok, _apps} = Application.ensure_all_started(:phoenix_pubsub)
    start_supervised!({Phoenix.PubSub, name: AshSDUI.PresenceTestPubSub})
    start_supervised!(TestPresence)
    :ok
  end

  defp socket(actor, opts \\ [presence: TestPresence, pubsub_server: AshSDUI.PresenceTestPubSub]) do
    %Phoenix.LiveView.Socket{
      transport_pid: self(),
      assigns: %{
        __changed__: %{},
        ash_sdui_opts: opts,
        ash_sdui_resource: Ticket,
        ash_sdui_context: %AshSDUI.Context{actor: actor},
        subject: @subject
      }
    }
  end

  defp topic, do: Presence.topic(Ticket, @subject)

  defp join_other(name) do
    pid = spawn(fn -> Process.sleep(:infinity) end)
    {:ok, _ref} = TestPresence.track(pid, topic(), "other-#{name}", %{name: name})
    pid
  end

  test "the topic names the resource and the record" do
    assert topic() == "ash_sdui:presence:AshSDUI.TestFixtures.Ticket:t-1"
  end

  test "tracks the viewer under the actor's name and lists only others" do
    join_other("Bob")

    socket = Presence.track(socket(%{name: "Ann"}))

    assert socket.assigns.ash_sdui_presence_topic == topic()
    assert socket.assigns.ash_sdui_presences == [%{name: "Bob"}]

    names = for {_key, %{metas: [meta | _]}} <- TestPresence.list(topic()), do: meta.name
    assert Enum.sort(names) == ["Ann", "Bob"]
  end

  test "falls back to username, email, then Someone" do
    parent = self()

    for actor <- [%{username: "ann"}, %{email: "bob@example.com"}, nil] do
      spawn(fn ->
        {:ok, _socket} = Presence.track({:ok, socket(actor)})
        send(parent, :tracked)
        Process.sleep(:infinity)
      end)

      assert_receive :tracked
    end

    names = for {_key, %{metas: [meta | _]}} <- TestPresence.list(topic()), do: meta.name
    assert Enum.sort(names) == ["Someone", "ann", "bob@example.com"]
  end

  test "a presence diff on the topic refreshes the others" do
    socket = Presence.track(socket(%{name: "Ann"}))
    assert socket.assigns.ash_sdui_presences == []

    join_other("Bob")
    assert_receive %Phoenix.Socket.Broadcast{event: "presence_diff"} = diff

    assert {:ok, socket} = Presence.handle_info(diff, socket)
    assert socket.assigns.ash_sdui_presences == [%{name: "Bob"}]
  end

  test "ignores diffs on other topics and other messages" do
    socket = Presence.track(socket(%{name: "Ann"}))

    assert Presence.handle_info(
             %Phoenix.Socket.Broadcast{event: "presence_diff", topic: "x"},
             socket
           ) ==
             :ignore

    assert Presence.handle_info(:tick, socket) == :ignore
  end

  test "does nothing without a presence module, a subject or a connection" do
    socket = socket(%{name: "Ann"}, [])
    assert Presence.track(socket) == socket

    disconnected = %{socket(%{name: "Ann"}) | transport_pid: nil}
    assert Presence.track(disconnected) == disconnected

    assert Presence.track(:other) == :other
    assert TestPresence.list(topic()) == %{}
  end
end
