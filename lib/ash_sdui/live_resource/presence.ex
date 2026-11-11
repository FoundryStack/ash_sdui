defmodule AshSDUI.LiveResource.Presence do
  @moduledoc """
  Tracks who has a record's show or edit view open when a LiveResource sets
  `presence: MyAppWeb.Presence` (a `Phoenix.Presence` module) and
  `pubsub_server: MyApp.PubSub`. Other viewers
  are assigned to `:ash_sdui_presences` as `%{name: name}` maps.
  """

  import Phoenix.Component, only: [assign: 3]

  def track({:ok, socket}), do: {:ok, track(socket)}

  def track(%Phoenix.LiveView.Socket{} = socket) do
    opts = socket.assigns[:ash_sdui_opts] || []
    presence = Keyword.get(opts, :presence)
    subject = socket.assigns[:subject]

    if presence && subject && Phoenix.LiveView.connected?(socket) do
      topic = topic(socket.assigns.ash_sdui_resource, subject)
      Phoenix.PubSub.subscribe(Keyword.fetch!(opts, :pubsub_server), topic)
      {:ok, _ref} = presence.track(self(), topic, key(), %{name: actor_name(socket)})

      socket
      |> assign(:ash_sdui_presence_topic, topic)
      |> assign_others(presence, topic)
    else
      socket
    end
  end

  def track(other), do: other

  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff", topic: topic}, socket) do
    if topic == socket.assigns[:ash_sdui_presence_topic] do
      presence = Keyword.fetch!(socket.assigns.ash_sdui_opts, :presence)
      {:ok, assign_others(socket, presence, topic)}
    else
      :ignore
    end
  end

  def handle_info(_message, _socket), do: :ignore

  def topic(resource, subject), do: "ash_sdui:presence:#{inspect(resource)}:#{subject.id}"

  defp assign_others(socket, presence, topic) do
    me = key()

    others =
      topic
      |> presence.list()
      |> Enum.reject(fn {key, _} -> key == me end)
      |> Enum.flat_map(fn {_key, %{metas: metas}} -> Enum.take(metas, 1) end)
      |> Enum.map(&%{name: &1.name})
      |> Enum.uniq()

    assign(socket, :ash_sdui_presences, others)
  end

  defp key, do: self() |> :erlang.pid_to_list() |> to_string()

  defp actor_name(socket) do
    actor = socket.assigns.ash_sdui_context.actor

    (actor && (Map.get(actor, :name) || Map.get(actor, :username) || Map.get(actor, :email))) ||
      AshSDUI.I18n.t("Someone")
  end
end
