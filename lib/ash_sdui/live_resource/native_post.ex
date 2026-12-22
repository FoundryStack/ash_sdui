defmodule AshSDUI.LiveResource.NativePost do
  @moduledoc false
  # A press or form sent without scripts (`AshSDUI.Components.Native`): the browser POSTs to
  # the screen's own address, the static render mounts the screen as for a GET, and
  # `run/2` passes the POST to the screen's own `handle_event/3`, the same code a socket
  # runs. A navigation the event asked for, or a finished event, answers 303 See Other
  # (with the flash); a form with errors or an open dialog is drawn in the answer.
  #
  # A shell screen drawn by an application component also takes the events that component
  # declares (`AshSDUI.NativeEvents`): `mount/2` accepts them, `run/3` passes them to the
  # component's `handle_native_event/3`, never to the screen's `handle_event/3`.

  import Phoenix.LiveView, only: [redirect: 2]

  @events ~w(save intent intent_submit intent_cancel bulk_action)
  @dropped ~w(_csrf_token _event _method)

  @doc false
  # Called in mount, while the static render still holds its conn. `extra` are the events
  # the shell's components declare.
  def mount(socket, extra \\ []) do
    case socket.private[:connect_info] do
      %Plug.Conn{method: "POST", body_params: %{"_event" => event} = body} = conn ->
        if event in @events or event in extra,
          do: capture(socket, conn, event, body),
          else: socket

      _other ->
        socket
    end
  end

  defp capture(socket, conn, event, body) do
    Phoenix.Component.assign(socket, :ash_sdui_post, %{
      event: event,
      params: Map.drop(body, @dropped),
      drop: Map.keys(body) -- Map.keys(conn.path_params),
      back: back(conn)
    })
  end

  @doc false
  # The screen reads its query from the address, not from the posted fields.
  def params(%{assigns: %{ash_sdui_post: %{drop: drop}}}, params), do: Map.drop(params, drop)
  def params(_socket, params), do: params

  @doc false
  # `component` is the `AshSDUI.NativeEvents` module of the screen, or nil.
  def run(owner, socket, component \\ nil)

  def run(owner, %{assigns: %{ash_sdui_post: %{} = post}} = socket, component) do
    socket = Phoenix.Component.assign(socket, :ash_sdui_post, nil)

    cond do
      post.event in @events ->
        socket |> dispatch(owner, post) |> answer(post.back)

      component && post.event in component.native_events() ->
        case component.handle_native_event(post.event, post.params, socket) do
          {:noreply, socket} -> answer(socket, post.back)
          {:invalid, socket} -> socket
        end

      true ->
        socket
    end
  end

  def run(_owner, socket, _component), do: socket

  # The dialog lives in the socket, so its POST names the intent and the record and opens
  # the dialog again before submitting it.
  defp dispatch(socket, owner, %{event: "intent_submit", params: params}) do
    opened =
      event(
        owner,
        "intent",
        %{"intent" => params["ash_sdui_intent"], "id" => params["ash_sdui_id"]},
        socket
      )

    if opened.assigns[:ash_sdui_intent_dialog],
      do: event(owner, "intent_submit", params, opened),
      else: opened
  end

  defp dispatch(socket, owner, %{event: event, params: params}),
    do: event(owner, event, params, socket)

  defp event(owner, event, params, socket) do
    {:noreply, socket} = owner.handle_event(event, params, socket)
    socket
  end

  defp answer(%{redirected: {:live, _kind, %{to: to}}} = socket, _back),
    do: redirect(%{socket | redirected: nil}, to: to, status: 303)

  defp answer(%{redirected: {:redirect, opts}} = socket, _back),
    do: %{socket | redirected: {:redirect, Map.put(opts, :status, 303)}}

  defp answer(socket, back) do
    if pending?(socket.assigns), do: socket, else: redirect(socket, to: back, status: 303)
  end

  defp pending?(%{ash_sdui_intent_dialog: dialog}) when not is_nil(dialog), do: true
  defp pending?(%{form: %{source: %{submitted_once?: true, valid?: false}}}), do: true
  defp pending?(_assigns), do: false

  defp back(%Plug.Conn{request_path: path, query_string: ""}), do: path
  defp back(%Plug.Conn{request_path: path, query_string: query}), do: path <> "?" <> query
end
