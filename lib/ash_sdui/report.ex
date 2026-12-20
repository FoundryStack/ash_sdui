defmodule AshSDUI.Report do
  @moduledoc """
  A report view: `view :name, report: [action: :generic_action, ...]` (FR-DS-46 to FR-DS-49).

  The rows come from a generic Ash action, not a read of the resource. The action runs with
  the view's actor and tenant and gets its public arguments from the URL params (the filters),
  `tab` with the active tab and `after` with the cursor; it returns
  `%{rows: [...], next: cursor | nil}` (or a plain list, one page). Paging is by that cursor
  only. The action owns the read, its filters, its keyset and its authorization.

  Tabs (`tabs: [name: Resource]`) show only to an actor who may read `Resource`. Messages on
  the `refresh_on` topics (a `Phoenix.Socket.Broadcast` on such a topic, or a
  `{tag, payload}` whose tag is in `refresh_messages`) re-read the report with the current URL,
  so on the same page, at most once per `throttle` milliseconds.
  """

  import Phoenix.Component, only: [assign: 3]

  alias AshSDUI.Binding.Source
  alias AshSDUI.View

  @engine_arguments ~w(tab after)

  @doc false
  # The resolved report of a view: the action, the filter fields, the tabs the actor may read
  # and the active one, the topics with the tenant, the refresh messages and the throttle.
  def config(ui, resource, %{report: [_ | _] = report}, context, params) do
    action = Ash.Resource.Info.action(resource, report[:action])

    filters =
      for %{public?: true, name: name} <- action.arguments,
          "#{name}" not in @engine_arguments,
          do: "#{name}"

    tabs =
      for {name, gate} <- report[:tabs],
          tab <- List.wrap(readable_tab(name, gate, context)),
          do: tab

    tab = Enum.find(tabs, List.first(tabs), &("#{&1.name}" == params["tab"]))

    %{
      action: action.name,
      arguments: Enum.map(action.arguments, &"#{&1.name}"),
      filters: filters,
      fields:
        ui
        |> AshSDUI.Form.action_fields(action.name, actor: context.actor, tenant: context.tenant)
        |> Enum.filter(&("#{&1.name}" in filters)),
      tabs: tabs,
      tab: tab && tab.name,
      topics: Enum.flat_map(report[:refresh_on], &List.wrap(Source.resolve_topic(&1, context))),
      refresh_messages: report[:refresh_messages],
      throttle: report[:throttle]
    }
  end

  def config(_ui, _resource, _view_meta, _context, _params), do: nil

  @doc false
  # The fields a report row shows: the names in `lines:`, else the declared fields that are not
  # the action's arguments.
  def fields(ui, %{report: report, lines: lines}) do
    declared = AshSDUI.Resource.Info.ui_fields(ui)

    case lines do
      [_ | _] ->
        for name <- List.flatten(lines),
            do:
              Enum.find(
                declared,
                %AshSDUI.Resource.UiField{name: name, order: 0},
                &(&1.name == name)
              )

      _ ->
        resource = AshSDUI.Resource.Info.for_resource(ui)
        arguments = Ash.Resource.Info.action(resource, report[:action]).arguments
        Enum.reject(declared, fn field -> Enum.any?(arguments, &(&1.name == field.name)) end)
    end
  end

  @doc false
  # Runs the report's action with the URL params and returns the screen's data assigns.
  def load(%View{resource: resource, context: context, assigns: %{report: report}}, params) do
    args =
      params
      |> Map.take(report.filters)
      |> Map.reject(fn {_name, value} -> value in ["", nil] end)
      |> put_known("tab", report.tab, report)
      |> put_known("after", params["after"], report)

    result =
      resource
      |> Ash.ActionInput.for_action(report.action, args,
        actor: context.actor,
        tenant: context.tenant
      )
      |> Ash.run_action()

    {rows, next, error} =
      case result do
        {:ok, %{rows: rows} = page} -> {rows, page[:next], nil}
        {:ok, rows} when is_list(rows) -> {rows, nil, nil}
        {:error, error} -> {[], nil, AshSDUI.Availability.reason(error)}
      end

    %{
      records: rows,
      subject: nil,
      form: nil,
      report_next: next,
      report_error: error,
      report_loaded_at: now()
    }
  end

  defp put_known(args, _name, value, _report) when value in [nil, ""], do: args

  defp put_known(args, name, value, report),
    do: if(name in report.arguments, do: Map.put(args, name, to_string(value)), else: args)

  defp readable_tab(name, gate, context) do
    {resource, label} =
      case gate do
        {resource, label} -> {resource, label}
        resource -> {resource, AshSDUI.Components.RecordList.labelize(name)}
      end

    read = Ash.Resource.Info.primary_action!(resource, :read).name

    if Ash.can?({resource, read}, context.actor, tenant: context.tenant, maybe_is: true),
      do: %{name: name, label: label}
  rescue
    _ -> nil
  end

  @doc false
  # A press of next, first, a tab or the filter form: the next URL. Anything but the cursor
  # starts again from the first page.
  def patch(socket, params) do
    uri = URI.parse(socket.assigns[:ash_sdui_uri] || "/")
    current = URI.decode_query(uri.query || "")
    filters = socket.assigns.ash_sdui_view.assigns.report.filters

    next =
      case params do
        %{"after" => ""} ->
          Map.delete(current, "after")

        %{"after" => cursor} ->
          Map.put(current, "after", cursor)

        %{"tab" => tab} ->
          current |> Map.delete("after") |> Map.put("tab", tab)

        %{"filter" => form} ->
          current |> Map.drop(["after" | filters]) |> Map.merge(present(form, filters))

        _other ->
          current
      end

    query = if next == %{}, do: "", else: "?" <> URI.encode_query(next)
    Phoenix.LiveView.push_patch(socket, to: (uri.path || "/") <> query)
  end

  defp present(form, filters),
    do: form |> Map.take(filters) |> Map.reject(fn {_name, value} -> value == "" end)

  @doc false
  def subscribe(socket, nil, _view), do: socket

  def subscribe(socket, pubsub_server, %View{assigns: %{report: %{topics: topics}}}) do
    Enum.each(topics, &Phoenix.PubSub.subscribe(pubsub_server, &1))
    socket
  end

  def subscribe(socket, _pubsub_server, _view), do: socket

  @doc false
  # `{:ok, socket}` when the message is the report's: a notification schedules one re-read, the
  # timer re-reads with the current params; `:ignore` otherwise.
  def handle_info(
        reload,
        message,
        %{assigns: %{ash_sdui_view: %View{assigns: %{report: %{} = report}}}} = socket
      ) do
    cond do
      message == :ash_sdui_report_refresh ->
        {:ok, socket |> assign(:ash_sdui_report_timer, nil) |> reload.()}

      not trigger?(report, message) ->
        :ignore

      is_reference(socket.assigns[:ash_sdui_report_timer]) ->
        {:ok, socket}

      true ->
        wait = max(report.throttle - (now() - (socket.assigns[:report_loaded_at] || 0)), 0)
        timer = Process.send_after(self(), :ash_sdui_report_refresh, wait)
        {:ok, assign(socket, :ash_sdui_report_timer, timer)}
    end
  end

  def handle_info(_reload, _message, _socket), do: :ignore

  defp trigger?(report, %Phoenix.Socket.Broadcast{topic: topic}), do: topic in report.topics
  defp trigger?(report, {tag, _payload}) when is_atom(tag), do: tag in report.refresh_messages
  defp trigger?(_report, _message), do: false

  defp now, do: System.monotonic_time(:millisecond)
end
