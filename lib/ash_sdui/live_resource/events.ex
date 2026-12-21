defmodule AshSDUI.LiveResource.Events do
  @moduledoc false

  import Phoenix.LiveView
  alias AshSDUI.I18n

  alias AshSDUI.LiveResource.ActionIntent
  alias AshSDUI.LiveResource.LineItemsEvents
  alias AshSDUI.LiveResource.IntentDispatch
  alias AshSDUI.LiveResource.QueryPatch
  alias AshSDUI.LiveResource.Runtime
  alias AshSDUI.Runtime.Errors
  alias AshSDUI.Runtime.State, as: RuntimeState
  alias AshSDUI.Query

  def handle(
        _owner,
        "validate",
        %{"_target" => ["ash_sdui_option_search", name]} = params,
        socket
      ) do
    term = get_in(params, ["ash_sdui_option_search", name]) || ""
    {:noreply, Runtime.search_options(socket, name, term)}
  end

  def handle(owner, "validate", params, socket) do
    form_name = Runtime.form_name(socket.assigns.ash_sdui_resource, socket.assigns.ash_sdui_opts)

    {form_params, socket} =
      case owner.ash_sdui_transform_validate_params(
             socket.assigns.ash_sdui_mode,
             Map.get(params, form_name, %{}),
             socket
           ) do
        {form_params, %Phoenix.LiveView.Socket{} = socket} -> {form_params, socket}
        form_params -> {form_params, socket}
      end

    socket = LineItemsEvents.track_edit(socket, params)
    form = ash_phoenix_form!().validate(socket.assigns.form.source, form_params)
    {:noreply, Phoenix.Component.assign(socket, :form, Phoenix.Component.to_form(form))}
  end

  def handle(_owner, "line_items_" <> _ = event, params, socket) do
    {:noreply, LineItemsEvents.handle(event, params, socket)}
  end

  def handle(_owner, "nested_add_form", %{"path" => path}, socket) do
    form = ash_phoenix_form!().add_form(socket.assigns.form.source, path)
    {:noreply, Phoenix.Component.assign(socket, :form, Phoenix.Component.to_form(form))}
  end

  def handle(_owner, "nested_remove_form", %{"path" => path}, socket) do
    form = ash_phoenix_form!().remove_form(socket.assigns.form.source, path)
    {:noreply, Phoenix.Component.assign(socket, :form, Phoenix.Component.to_form(form))}
  end

  def handle(_owner, "nested_sort_form", %{"path" => path, "direction" => direction}, socket) do
    instruction =
      case direction do
        "decrement" -> :decrement
        _ -> :increment
      end

    form = ash_phoenix_form!().sort_forms(socket.assigns.form.source, path, instruction)
    {:noreply, Phoenix.Component.assign(socket, :form, Phoenix.Component.to_form(form))}
  end

  def handle(_owner, "query", params, %{assigns: %{ash_sdui_view: view}} = socket) do
    {:noreply, QueryPatch.patch_query(socket, Query.update(view.state.query, :params, params))}
  end

  def handle(_owner, "sort", %{"field" => field} = params, socket) do
    query = socket.assigns.ash_sdui_view.state.query
    direction = next_sort_direction(query, field, Map.get(params, "direction"))

    {:noreply,
     QueryPatch.patch_query(
       socket,
       Query.update(query, :sort, %{"sort" => sort_param(field, direction)})
     )}
  end

  def handle(_owner, "paginate", %{"offset" => offset}, socket) do
    query = socket.assigns.ash_sdui_view.state.query

    {:noreply,
     QueryPatch.patch_query(socket, Query.update(query, :paginate, %{"offset" => offset}))}
  end

  def handle(_owner, "tree_toggle", %{"id" => id}, socket) do
    query = socket.assigns.ash_sdui_view.state.query
    {:noreply, QueryPatch.patch_query(socket, Query.toggle_expanded(query, id))}
  end

  def handle(_owner, "card_tab", %{"name" => name}, socket) do
    uri = URI.parse(socket.assigns[:ash_sdui_uri] || "/")
    params = uri.query |> Kernel.||("") |> URI.decode_query() |> Map.put("tab", name)
    {:noreply, push_patch(socket, to: (uri.path || "/") <> "?" <> URI.encode_query(params))}
  end

  def handle(_owner, "report", params, socket),
    do: {:noreply, AshSDUI.Report.patch(socket, params)}

  def handle(owner, "reorder", %{"id" => id, "to" => to}, socket) do
    {:noreply, AshSDUI.LiveResource.Reorder.run(owner, socket, id, to)}
  end

  def handle(_owner, "archived_toggle", _params, socket) do
    query = socket.assigns.ash_sdui_view.state.query
    {:noreply, QueryPatch.patch_query(socket, Query.toggle_archived(query))}
  end

  def handle(_owner, "reset_query", _params, socket) do
    query = socket.assigns.ash_sdui_view.state.query
    {:noreply, QueryPatch.patch_query(socket, Query.update(query, :reset, %{}))}
  end

  def handle(owner, "refresh", params, socket) do
    {:noreply, Runtime.refresh_socket(owner, socket, params)}
  end

  def handle(_owner, "select", params, socket) do
    {:noreply, Runtime.update_selection(socket, params)}
  end

  def handle(_owner, "workflow", params, socket) do
    {:noreply, Runtime.update_workflow(socket, params)}
  end

  def handle(owner, "intent", params, socket) do
    {:noreply, IntentDispatch.dispatch(owner, params, socket)}
  end

  def handle(_owner, "intent_validate", params, socket) do
    {:noreply, ActionIntent.validate(socket, params)}
  end

  def handle(owner, "intent_submit", params, socket) do
    {:noreply, ActionIntent.submit(owner, socket, params)}
  end

  def handle(_owner, "intent_cancel", _params, socket) do
    {:noreply, ActionIntent.cancel(socket)}
  end

  def handle(owner, "save", params, socket) do
    form_name = Runtime.form_name(socket.assigns.ash_sdui_resource, socket.assigns.ash_sdui_opts)

    socket =
      update_runtime_state(socket, fn state ->
        RuntimeState.begin_operation(state, :save, %{kind: :form})
      end)

    form_params =
      owner.ash_sdui_transform_form_params(
        socket.assigns.ash_sdui_mode,
        Map.get(params, form_name, %{}),
        socket
      )

    lock = socket.assigns.ash_sdui_view.optimistic_lock

    case ash_phoenix_form!().submit(socket.assigns.form.source,
           params: form_params,
           before_submit: &AshSDUI.OptimisticLock.prepare(&1, lock)
         ) do
      {:ok, record} ->
        socket =
          owner.ash_sdui_after_save(record, socket)
          |> update_runtime_state(fn state -> RuntimeState.complete_operation(state, :save) end)

        {:noreply, socket}

      {:error, form} ->
        socket =
          socket
          |> update_runtime_state(fn state ->
            RuntimeState.rollback_operation(state, :save, %{reason: :validation_error})
          end)
          |> Phoenix.Component.assign(:form, Phoenix.Component.to_form(form))

        {:noreply, socket}
    end
  end

  def handle(_owner, "delete", %{"id" => id}, socket) do
    resource = socket.assigns.ash_sdui_resource
    view = socket.assigns.ash_sdui_view

    socket =
      update_runtime_state(socket, fn state ->
        RuntimeState.begin_operation(state, :delete, %{
          kind: :resource,
          target: resource,
          payload: %{id: id}
        })
      end)

    ash_opts = Runtime.ash_opts(resource, view.context, socket.assigns.ash_sdui_opts)

    with {:ok, record} <- Ash.get(resource, id, ash_opts),
         :ok <- Ash.destroy(record, ash_opts) do
      socket =
        socket
        |> put_flash(:info, I18n.t("Deleted."))
        |> reload_index()
        |> update_runtime_state(fn state -> RuntimeState.complete_operation(state, :delete) end)

      {:noreply, socket}
    else
      reason ->
        socket =
          socket
          |> update_runtime_state(fn state ->
            RuntimeState.rollback_operation(state, :delete, %{reason: reason})
          end)
          |> put_flash(:error, delete_error_message(reason))

        {:noreply, socket}
    end
  end

  def handle(_owner, "bulk_action", %{"name" => name} = params, socket) do
    # A post without scripts brings the checked rows with it; a socket selected them before.
    socket =
      case params do
        %{"ids" => ids} when is_list(ids) -> Runtime.update_selection(socket, %{"ids" => ids})
        _selected -> socket
      end

    {:noreply, AshSDUI.LiveResource.BulkActions.run(socket, name)}
  end

  def handle(_owner, _event, _params, socket), do: {:noreply, socket}

  defp delete_error_message(reason) do
    Errors.log("AshSDUI could not delete a record", reason)

    if Errors.forbidden?(reason),
      do: Errors.message(reason),
      else: I18n.t("Could not delete record.")
  end

  def reload_index(
        %{assigns: %{ash_sdui_mode: :index, ash_sdui_view: view, ash_sdui_opts: opts}} = socket
      ) do
    params = socket.assigns[:ash_sdui_params] || %{}

    case Runtime.load_bindings(view, opts, params) do
      {:ok, bindings} ->
        runtime_view = Runtime.enrich_view(view, bindings)

        socket
        |> Phoenix.Component.assign(:ash_sdui_bindings, bindings)
        |> Phoenix.Component.assign(:ash_sdui_state, runtime_view.state)
        |> Phoenix.Component.assign(:ash_sdui_view, runtime_view)
        |> Runtime.sync_socket(
          nil,
          socket.assigns.ash_sdui_mode,
          params,
          runtime_view,
          bindings,
          opts
        )
        |> case do
          {:ok, synced} -> synced
          {:error, _reason} -> socket
        end

      {:error, _reason} ->
        socket
    end
  end

  # A deleted detail record has nothing left to show; go back to its index.
  def reload_index(%{assigns: %{ash_sdui_mode: :show, ash_sdui_opts: opts}} = socket) do
    case {Keyword.get(opts, :base_path), Keyword.get(opts, :screen_target)} do
      {nil, _} -> socket
      {base_path, :patch} -> push_patch(socket, to: base_path)
      {base_path, _} -> push_navigate(socket, to: base_path)
    end
  end

  def reload_index(socket), do: socket

  defp update_runtime_state(socket, fun) when is_function(fun, 1) do
    state = RuntimeState.update(socket.assigns.ash_sdui_state, fun)
    view = %{socket.assigns.ash_sdui_view | state: state}

    socket
    |> Phoenix.Component.assign(:ash_sdui_state, state)
    |> Phoenix.Component.assign(:ash_sdui_view, view)
  end

  defp next_sort_direction(%Query{sort: sort}, field, requested) do
    cond do
      requested in ["asc", "desc"] ->
        String.to_atom(requested)

      Enum.any?(sort, &match?({^field, :asc}, &1)) or
          Enum.any?(sort, &(&1 == String.to_existing_atom(field))) ->
        :desc

      true ->
        :asc
    end
  rescue
    _ -> :asc
  end

  defp sort_param(field, :desc), do: "-" <> field
  defp sort_param(field, _direction), do: field

  defp ash_phoenix_form! do
    module = Module.concat([AshPhoenix, Form])

    if Code.ensure_loaded?(module) do
      module
    else
      raise "AshSDUI.LiveResource form views require ash_phoenix"
    end
  end
end
