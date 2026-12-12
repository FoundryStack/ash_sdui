defmodule AshSDUI.LiveResource.IntentDispatch do
  @moduledoc false

  import Phoenix.LiveView

  alias AshSDUI.Intent
  alias AshSDUI.LiveResource.Runtime
  alias AshSDUI.Runtime.State, as: RuntimeState
  alias AshSDUI.View

  def dispatch(owner, %{"intent" => intent_name} = params, socket) do
    with {:ok, intent} <- lookup_intent(socket.assigns.ash_sdui_view, intent_name),
         {:ok, command} <- Intent.command(intent, params, intent_runtime(socket, params)) do
      socket =
        update_runtime_state(socket, fn state ->
          RuntimeState.begin_operation(state, intent.name, %{
            kind: command.type,
            target: intent.target,
            payload: command.payload,
            optimistic: command.meta
          })
        end)

      socket = apply_command(owner, socket, command)

      socket
      |> update_runtime_state(fn state ->
        RuntimeState.complete_operation(state, intent.name)
      end)
    else
      {:error, reason} ->
        socket
        |> update_runtime_state(fn state ->
          RuntimeState.rollback_operation(state, Map.get(params, "intent", :intent), %{
            reason: reason
          })
        end)
        |> put_flash(:error, "Intent could not be executed.")
    end
  end

  def dispatch(_owner, _params, socket), do: socket

  defp apply_command(_owner, socket, %{type: :navigate, meta: %{to: to}}) do
    push_navigate(socket, to: to)
  end

  defp apply_command(_owner, socket, %{type: :patch, meta: %{to: to}}) do
    push_patch(socket, to: to)
  end

  defp apply_command(owner, socket, %{type: :refresh, meta: meta}) do
    Runtime.refresh_socket(owner, socket, refresh_params(meta))
  end

  defp apply_command(_owner, socket, %{
         type: :select,
         meta: %{operation: operation},
         payload: payload
       }) do
    selection_params =
      payload
      |> Map.take(["id", :id])
      |> Map.put_new("operation", normalize_selection_operation(operation))

    Runtime.update_selection(socket, selection_params)
  end

  defp apply_command(_owner, socket, %{type: :workflow, meta: %{event: event}}) do
    Runtime.update_workflow(socket, %{"event" => to_string(event)})
  end

  defp apply_command(_owner, socket, %{type: :event, meta: %{event: event}, payload: payload}) do
    socket
    |> put_flash(:info, "Triggered #{event}.")
    |> update_runtime_state(fn state ->
      %{state | assigns: Map.put(state.assigns || %{}, :last_event, payload)}
    end)
  end

  defp apply_command(owner, socket, %{
         type: :ash_action,
         meta: %{action: action},
         payload: payload
       }) do
    resource = socket.assigns.ash_sdui_resource

    case run_action(socket, resource, Ash.Resource.Info.action(resource, action), payload) do
      :form ->
        put_flash(socket, :info, "Use the generated form flow to run this action.")

      :ok ->
        socket
        |> put_flash(:info, "Done.")
        |> then(&Runtime.refresh_socket(owner, &1, %{}))

      {:error, reason} ->
        socket
        |> update_runtime_state(fn state ->
          RuntimeState.record_error(state, action, reason)
        end)
        |> put_flash(:error, "Action could not be run.")
    end
  end

  defp apply_command(_owner, socket, _command), do: socket

  # Runs actions that need no form input: update/destroy on the row record, or a
  # generic action. Create actions and actions without a record go through forms.
  defp run_action(socket, resource, %{type: type} = action, payload)
       when type in [:update, :destroy] do
    opts = ash_opts(socket, resource)

    with id when not is_nil(id) <- payload["id"] || payload[:id],
         {:ok, record} <- Ash.get(resource, id, opts) do
      result =
        case type do
          :update -> Ash.update(record, %{}, [action: action.name] ++ opts)
          :destroy -> Ash.destroy(record, [action: action.name] ++ opts)
        end

      case result do
        :ok -> :ok
        {:ok, _} -> :ok
        {:error, reason} -> {:error, reason}
      end
    else
      nil -> :form
      {:error, reason} -> {:error, reason}
    end
  end

  defp run_action(socket, resource, %{type: :action} = action, _payload) do
    opts = ash_opts(socket, resource)

    resource
    |> Ash.ActionInput.for_action(action.name, %{}, Keyword.take(opts, [:actor, :tenant]))
    |> Ash.run_action(opts)
    |> case do
      :ok -> :ok
      {:ok, _} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp run_action(_socket, _resource, _action, _payload), do: :form

  defp ash_opts(socket, resource) do
    Runtime.ash_opts(resource, socket.assigns.ash_sdui_context, socket.assigns.ash_sdui_opts)
  end

  defp lookup_intent(%View{intents: intents}, intent_name) do
    intent_atom =
      cond do
        is_atom(intent_name) -> intent_name
        is_binary(intent_name) -> String.to_existing_atom(intent_name)
        true -> intent_name
      end

    case Enum.find(intents, &(&1.name == intent_atom)) do
      nil -> {:error, :intent_not_found}
      intent -> {:ok, intent}
    end
  rescue
    ArgumentError -> {:error, :invalid_intent}
  end

  defp intent_runtime(socket, params) do
    %{
      actor: socket.assigns.ash_sdui_context.actor,
      tenant: socket.assigns.ash_sdui_context.tenant,
      domain: Runtime.root_domain(socket.assigns.ash_sdui_resource, socket.assigns.ash_sdui_opts),
      resource: socket.assigns.ash_sdui_resource,
      record: socket.assigns[:subject],
      params: params
    }
  end

  defp refresh_params(%{binding: nil}), do: %{}
  defp refresh_params(%{binding: :view}), do: %{}

  defp refresh_params(%{binding: binding}) when is_atom(binding),
    do: %{"binding" => Atom.to_string(binding)}

  defp refresh_params(_meta), do: %{}

  defp normalize_selection_operation({mode, _opts}) when is_atom(mode), do: Atom.to_string(mode)
  defp normalize_selection_operation(mode) when is_atom(mode), do: Atom.to_string(mode)
  defp normalize_selection_operation(mode) when is_binary(mode), do: mode
  defp normalize_selection_operation(_mode), do: "toggle"

  defp update_runtime_state(socket, fun) do
    state = AshSDUI.Runtime.State.update(socket.assigns.ash_sdui_state, fun)
    view = %{socket.assigns.ash_sdui_view | state: state}

    socket
    |> Phoenix.Component.assign(:ash_sdui_state, state)
    |> Phoenix.Component.assign(:ash_sdui_view, view)
  end
end
