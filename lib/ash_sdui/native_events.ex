defmodule AshSDUI.NativeEvents do
  @moduledoc """
  Events of an application component on a shell screen that work without scripts.

  A screen drawn by a component (a `components:` entry of `ash_sdui_routes/2`, either
  `{resource, mode, {Mod, :fun}}` or `{name, {Mod, :fun}}`) may hold its own controls, for
  example a live component with its own form. With a socket they run on the live component.
  Without scripts the browser POSTs them to the screen's own address with `_event`
  (`AshSDUI.Components.Native.press/1` and `fields/1`). The shell passes such a POST on only
  when the module of the entry implements this behaviour and lists the event in
  `native_events/0`; any other event is drawn as a GET and runs nothing. ash_sdui's own
  events (`save`, `intent`, ...) are never passed to the component.

      defmodule MyAppWeb.AccountCard do
        use Phoenix.Component
        @behaviour AshSDUI.NativeEvents

        def card(assigns), do: ...

        @impl AshSDUI.NativeEvents
        def native_events, do: ~w(set_limit)

        @impl AshSDUI.NativeEvents
        def handle_native_event("set_limit", params, socket) do
          scope = [actor: socket.assigns.ash_sdui_context.actor,
                   tenant: socket.assigns.ash_sdui_context.tenant]

          case MyApp.set_limit(socket.assigns.subject, params, scope) do
            {:ok, _} -> {:noreply, put_flash(socket, :info, "Saved")}
            {:error, form} -> {:invalid, assign(socket, :limit_form, form)}
          end
        end
      end

  `handle_native_event/3` gets the screen's socket as the static render built it: the same
  actor, tenant and record (`ash_sdui_context`, `subject`) a GET of the address has, and the
  posted fields without `_csrf_token`, `_event` and `_method`. It returns:

    * `{:noreply, socket}` - the event is done. A navigation it asked for answers 303 See
      Other there, otherwise 303 to the screen's address; the flash goes with it.
    * `{:invalid, socket}` - the screen is drawn in the answer with this socket, for example
      a form with its errors and the typed values in an assign the component reads.
  """

  @doc "The `_event` names this component's screen accepts by POST."
  @callback native_events() :: [String.t()]

  @doc "Runs one posted event on the screen's socket."
  @callback handle_native_event(
              event :: String.t(),
              params :: map,
              socket :: Phoenix.LiveView.Socket.t()
            ) :: {:noreply, Phoenix.LiveView.Socket.t()} | {:invalid, Phoenix.LiveView.Socket.t()}

  @doc false
  # The module of a `components:` entry that implements this behaviour, or nil.
  @spec handler(module | nil) :: module | nil
  def handler(module) when is_atom(module) and not is_nil(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :native_events, 0) and
         function_exported?(module, :handle_native_event, 3),
       do: module
  end

  def handler(_other), do: nil

  @doc false
  # Every event a `components:` entry of the shell config declares.
  @spec events(map) :: [String.t()]
  def events(config) do
    config
    |> Map.get(:components, [])
    |> Enum.flat_map(fn entry ->
      case entry |> component_module() |> handler() do
        nil -> []
        module -> module.native_events()
      end
    end)
    |> Enum.uniq()
  end

  @doc false
  # The handler of the shell's top layer: its component, or the component that draws its
  # resource screen.
  @spec for_layer(map, map | nil) :: module | nil
  def for_layer(_config, %{kind: :component, component: {module, _function}}), do: handler(module)

  def for_layer(config, %{kind: :resource, resource: resource, mode: mode}) do
    config
    |> Map.get(:components, [])
    |> Enum.find_value(fn
      {^resource, ^mode, {module, _function}} -> handler(module)
      _other -> nil
    end)
  end

  def for_layer(_config, _layer), do: nil

  defp component_module({_resource, _mode, {module, _function}}), do: module
  defp component_module({_name, {module, _function}}), do: module
  defp component_module(_other), do: nil
end
