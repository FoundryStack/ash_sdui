defmodule AshSDUI.Components.Grid do
  @moduledoc """
  SDUI node `AshSDUI.Grid@v1`: renders an `AshSDUI.Grid` module as a stateful grid.
  """

  use Phoenix.Component

  def __ash_sdui_component_name__, do: "AshSDUI.Grid@v1"
  def __ash_sdui_fragment__, do: ""
  def __ash_sdui_subject_types__, do: []

  attr(:grid, :any, required: true, doc: "`AshSDUI.Grid` struct or a module using it.")
  attr(:id, :string, default: nil)
  attr(:record, :any, default: nil, doc: "Subject record, read by `{:subject, key}` arguments.")
  attr(:params, :map, default: %{})
  attr(:context, :any, default: nil)
  attr(:title, :string, default: nil)

  def render(assigns) do
    assigns =
      assigns
      |> Map.put_new(:title, nil)
      |> Map.put_new(:record, nil)
      |> Map.put_new(:params, %{})
      |> Map.put_new(:context, nil)
      |> Map.put(:id, assigns[:id] || AshSDUI.Grid.spec(assigns.grid).id)

    ~H"""
    <h1 :if={@title} class="mb-4 text-2xl font-semibold">{@title}</h1>
    <.live_component
      module={AshSDUI.Components.GridLive}
      id={@id}
      grid={@grid}
      record={@record}
      params={@params}
      context={@context}
    />
    """
  end
end

defmodule AshSDUI.Components.GridLive do
  @moduledoc """
  Stateful part of `AshSDUI.Components.Grid`: collapse, cell edit, drag and drop
  with snap back, item actions with inputs and toolbar commands.
  """

  use Phoenix.LiveComponent

  alias AshSDUI.Components.Unavailable
  alias AshSDUI.Grid
  alias AshSDUI.I18n

  @impl true
  def update(assigns, socket) do
    grid = Grid.spec(assigns.grid)

    base = %{
      subject: assigns[:record],
      params: assigns[:params] || %{},
      context: context_map(assigns[:context])
    }

    socket = assign(socket, id: assigns.id, grid: grid, base: base)

    cond do
      not connected?(socket) ->
        {:ok, assign(socket, model: nil, load_error: nil)}

      socket.assigns[:source_key] == {grid, base} ->
        {:ok, socket}

      true ->
        {:ok,
         socket
         |> assign(
           source_key: {grid, base},
           editing: nil,
           edit_error: nil,
           pending: %{},
           rejected: %{},
           open_action: nil,
           action_error: nil,
           notice: nil,
           offset: 0,
           total_target: total_target(grid)
         )
         |> reload(true)}
    end
  end

  defp total_target(%{column_totals: %{convert: %{targets: [%{name: name} | _]}}}), do: name
  defp total_target(_grid), do: nil

  defp context_map(nil), do: %{}
  defp context_map(%_{} = context), do: Map.from_struct(context)
  defp context_map(context) when is_map(context), do: context
  defp context_map(context) when is_list(context), do: Map.new(context)

  defp reload(socket, first? \\ false) do
    case Grid.load(socket.assigns.grid, socket.assigns.base) do
      {:ok, model} ->
        socket
        |> assign(model: model, load_error: nil)
        |> then(fn socket ->
          if first?,
            do: assign(socket, :collapsed, Grid.initial_collapsed(socket.assigns.grid, model)),
            else: socket
        end)

      {:error, reason} ->
        socket
        |> assign(load_error: reason)
        |> assign_new(:model, fn -> nil end)
        |> assign_new(:collapsed, fn -> MapSet.new() end)
    end
  end

  @impl true
  def handle_event("toggle", %{"row" => row}, socket) do
    collapsed = socket.assigns.collapsed

    collapsed =
      if MapSet.member?(collapsed, row),
        do: MapSet.delete(collapsed, row),
        else: MapSet.put(collapsed, row)

    {:noreply, assign(socket, :collapsed, collapsed)}
  end

  def handle_event("totals", %{"target" => target}, socket) do
    with %{convert: %{targets: targets}} <- socket.assigns.grid.column_totals,
         %{name: name} <- Enum.find(targets, &(to_string(&1.name) == target)) do
      {:noreply, assign(socket, :total_target, name)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("window", %{"offset" => offset}, socket) when is_integer(offset) do
    {:noreply, assign(socket, :offset, max(offset, 0))}
  end

  def handle_event("edit", %{"cell" => cell}, socket) do
    with [row, column] <- String.split(cell, "|", parts: 2),
         true <- editable?(socket.assigns.model, row, column) do
      {:noreply, assign(socket, editing: {row, column}, edit_error: nil)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("cancel", _params, socket) do
    {:noreply, assign(socket, editing: nil, edit_error: nil, open_action: nil, action_error: nil)}
  end

  def handle_event("save", %{"row" => row, "column" => column, "value" => value}, socket) do
    %{grid: grid, model: model} = socket.assigns

    if grid.edit && editable?(model, row, column) do
      env = Grid.env(model, socket.assigns.base, %{row_id: row, column_id: column, value: value})

      case Grid.run(grid.edit, env) do
        {:ok, _} -> {:noreply, socket |> assign(editing: nil, edit_error: nil) |> reload()}
        {:error, reason} -> {:noreply, assign(socket, edit_error: reason)}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_event(
        "move",
        %{"item_id" => item_id, "row_id" => row, "column_id" => column},
        socket
      ) do
    %{grid: grid, model: model} = socket.assigns

    case Map.get(model.items, item_id) do
      nil ->
        {:noreply, socket}

      {from_row, from_column, item} ->
        target = Map.get(model.column_index, column)

        cond do
          is_nil(grid.move) or is_nil(target) or not Map.has_key?(model.row_index, row) ->
            {:noreply, socket}

          {to_string(from_row), to_string(from_column)} == {row, column} ->
            {:noreply, socket}

          Map.get(item, :movable?, true) == false ->
            {:noreply,
             reject(
               socket,
               item_id,
               Map.get(item, :reason) || I18n.t("This item cannot be moved.")
             )}

          Map.get(target, :drop?, true) == false ->
            {:noreply,
             reject(
               socket,
               item_id,
               I18n.t("Items cannot be dropped on %{label}.", label: target.label)
             )}

          true ->
            env =
              Grid.env(model, socket.assigns.base, %{
                item_id: item_id,
                to_row_id: row,
                to_column_id: column
              })

            {:noreply,
             socket
             |> assign(:pending, Map.put(socket.assigns.pending, item_id, {row, column}))
             |> assign(:rejected, Map.delete(socket.assigns.rejected, item_id))
             |> start_async({:move, item_id}, fn -> Grid.run(grid.move, env) end)}
        end
    end
  end

  def handle_event("open_action", %{"item" => item_id, "action" => name}, socket) do
    with {:ok, action} <- item_action(socket, item_id, name) do
      if action.inputs == [],
        do: {:noreply, run_item_action(socket, item_id, action, %{})},
        else: {:noreply, assign(socket, open_action: {item_id, name}, action_error: nil)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("item_action", %{"item" => item_id, "action" => name} = params, socket) do
    case item_action(socket, item_id, name) do
      {:ok, action} ->
        {:noreply, run_item_action(socket, item_id, action, params["inputs"] || %{})}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("command", %{"command" => name}, socket) do
    case Enum.find(socket.assigns.model.commands, &(to_string(elem(&1, 0).name) == name)) do
      nil ->
        {:noreply, socket}

      {_command, {:disabled, reason}} ->
        {:noreply, assign(socket, notice: {:error, reason})}

      {command, :ok} ->
        case Grid.run(command, Grid.env(socket.assigns.model, socket.assigns.base, %{})) do
          {:ok, _} ->
            {:noreply,
             socket
             |> assign(
               notice:
                 {:ok, Map.get(command, :done) || I18n.t("%{label}: done.", label: command.label)}
             )
             |> reload()}

          {:error, reason} ->
            {:noreply, assign(socket, notice: {:error, reason})}
        end
    end
  end

  @impl true
  def handle_async({:move, item_id}, result, socket) do
    socket = assign(socket, :pending, Map.delete(socket.assigns.pending, item_id))

    case result do
      {:ok, {:ok, _}} -> {:noreply, reload(socket)}
      {:ok, {:error, reason}} -> {:noreply, reject(socket, item_id, reason)}
      {:exit, reason} -> {:noreply, reject(socket, item_id, Grid.reason(reason))}
    end
  end

  defp reject(socket, item_id, reason) do
    assign(socket, :rejected, Map.put(socket.assigns.rejected, item_id, reason))
  end

  defp item_action(socket, item_id, name) do
    socket.assigns.model.actions
    |> Map.get(item_id, [])
    |> Enum.find_value(:error, fn
      {%{name: action_name} = action, :ok} -> to_string(action_name) == name && {:ok, action}
      _ -> false
    end)
  end

  defp run_item_action(socket, item_id, action, inputs) do
    env = Grid.env(socket.assigns.model, socket.assigns.base, %{item_id: item_id, inputs: inputs})

    case Grid.run(action, env) do
      {:ok, _} ->
        socket |> assign(open_action: nil, action_error: nil) |> reload()

      {:error, reason} ->
        assign(socket, open_action: {item_id, to_string(action.name)}, action_error: reason)
    end
  end

  defp editable?(nil, _row, _column), do: false

  defp editable?(model, row, column) do
    with %{id: row_id} <- Map.get(model.row_index, row),
         %{id: column_id} <- Map.get(model.column_index, column),
         %{editable?: true} <- Map.get(model.cells, {row_id, column_id}) do
      true
    else
      _ -> false
    end
  end

  @impl true
  def render(%{model: nil, load_error: nil} = assigns) do
    ~H"""
    <div id={@id} class="skeleton h-32 w-full" data-grid={@grid.id} aria-busy="true"></div>
    """
  end

  def render(%{model: nil} = assigns) do
    ~H"""
    <div id={@id} class="alert alert-error" data-grid-error>{@load_error}</div>
    """
  end

  def render(assigns) do
    assigns =
      assigns
      |> window(Grid.visible_rows(assigns.model, assigns.collapsed))
      |> assign(:incoming, incoming(assigns.model, assigns.pending))

    ~H"""
    <div
      id={@id}
      phx-hook="AshSDUIGrid"
      phx-target={@myself}
      class="space-y-3"
      data-grid={@grid.id}
      data-window={@window && @grid.window}
      data-offset={@window && @offset}
      data-row-height={@window && @row_height}
    >
      <div :if={@model.commands != [] or @notice} class="flex flex-wrap items-center gap-2">
        <.action_button
          :for={{command, permission} <- @model.commands}
          class="btn btn-sm btn-outline"
          event="command"
          values={%{"phx-value-command" => command.name, "data-grid-command" => command.name}}
          permission={permission}
          myself={@myself}
        >
          {command.label}
        </.action_button>
        <span
          :if={@notice}
          class={["text-sm", elem(@notice, 0) == :error && "text-error"]}
          data-grid-notice
        >
          {elem(@notice, 1)}
        </span>
      </div>
      <div
        class={[
          "overflow-x-auto rounded-box border border-base-300",
          @window && "max-h-[75vh] overflow-y-auto"
        ]}
        data-grid-scroll
      >
        <table class={[
          "table table-xs table-pin-rows table-pin-cols [&_td]:text-right [&_td]:align-top",
          "[&_[data-editable]]:w-full [&_[data-editable]]:cursor-text [&_[data-editable]]:text-right [&_[data-editable]:hover]:underline",
          @window && "[&_tbody_tr]:h-8 [&_tbody_tr]:whitespace-nowrap"
        ]}>
          <thead>
            <tr>
              <th>{@grid.row_header}</th>
              <td :for={column <- @model.columns} class={tone(column[:tone])} data-column={column.id}>
                {column.label}
              </td>
              <td :if={@grid.row_totals}>{@grid.row_totals.label}</td>
            </tr>
          </thead>
          <tbody>
            <tr :if={@above > 0} style={"height: #{@above * @row_height}px"} data-grid-spacer></tr>
            <tr :for={{row, depth, parent?} <- @rows} data-row={row.id} class={tone(row[:tone])}>
              <th class="font-normal" style={"padding-left: #{0.5 + depth * 1.25}rem"}>
                <button
                  :if={parent?}
                  type="button"
                  class="btn btn-ghost btn-xs px-1"
                  phx-click="toggle"
                  phx-value-row={row.id}
                  phx-target={@myself}
                  data-grid-toggle={row.id}
                  aria-expanded={to_string(!MapSet.member?(@collapsed, to_string(row.id)))}
                >
                  {if MapSet.member?(@collapsed, to_string(row.id)), do: "+", else: "-"}
                </button>
                {row.label}
              </th>
              <.cell
                :for={column <- @model.columns}
                row={row}
                column={column}
                cell={Map.get(@model.cells, {row.id, column.id}, %{})}
                grid={@grid}
                model={@model}
                editing={@editing}
                edit_error={@edit_error}
                pending={@pending}
                incoming={Map.get(@incoming, {to_string(row.id), to_string(column.id)}, [])}
                rejected={@rejected}
                open_action={@open_action}
                action_error={@action_error}
                myself={@myself}
              />
              <td :if={@grid.row_totals} class="font-semibold" data-row-total={row.id}>
                {fmt(@grid, Map.get(@model.row_totals, row.id))}
              </td>
            </tr>
            <tr :if={@below > 0} style={"height: #{@below * @row_height}px"} data-grid-spacer></tr>
          </tbody>
          <tfoot :if={@grid.column_totals}>
            <tr>
              <th>
                {@grid.column_totals.label}
                <div :if={@grid.column_totals.convert} class="join mt-1 flex" data-total-switch>
                  <button
                    :for={target <- @grid.column_totals.convert.targets}
                    type="button"
                    class={["btn btn-xs join-item", target.name == @total_target && "btn-active"]}
                    aria-pressed={to_string(target.name == @total_target)}
                    phx-click="totals"
                    phx-value-target={target.name}
                    phx-target={@myself}
                    data-total-target={target.name}
                  >
                    {target.label}
                  </button>
                </div>
              </th>
              <td :for={column <- @model.columns} data-column-total={column.id}>
                <.total grid={@grid} value={column_total(@model, @total_target, column.id)} />
              </td>
              <td :if={@grid.row_totals}></td>
            </tr>
          </tfoot>
        </table>
      </div>
    </div>
    """
  end

  @row_height 32

  defp window(assigns, rows) do
    count = length(rows)
    size = assigns.grid.window

    if size && count > size do
      offset = assigns.offset |> min(count - size) |> max(0)

      assign(assigns,
        rows: Enum.slice(rows, offset, size),
        window: true,
        offset: offset,
        row_height: @row_height,
        above: offset,
        below: count - offset - size
      )
    else
      assign(assigns, rows: rows, window: false, row_height: @row_height, above: 0, below: 0)
    end
  end

  defp column_total(model, target, column_id) do
    model.converted_totals |> Map.get(target, model.column_totals) |> Map.get(column_id)
  end

  defp total(%{value: value} = assigns) when is_list(value) do
    ~H"""
    <div :for={{key, sum} <- @value} data-total-group={key}>{fmt(@grid, sum)} {key}</div>
    """
  end

  defp total(assigns), do: ~H"{fmt(@grid, @value)}"

  defp cell(assigns) do
    key = {to_string(assigns.row.id), to_string(assigns.column.id)}

    assigns =
      assigns
      |> assign(:key, key)
      |> assign(:editing?, assigns.editing == key)
      |> assign(:reason, Map.get(assigns.cell, :reason))
      |> assign(
        :items,
        Enum.reject(
          Map.get(assigns.cell, :items, []),
          &Map.has_key?(assigns.pending, to_string(&1.id))
        )
      )

    ~H"""
    <td
      class={tone(@cell[:tone])}
      data-cell={"#{elem(@key, 0)}|#{elem(@key, 1)}"}
      data-grid-drop={@grid.move && Map.get(@column, :drop?, true) && "true"}
    >
      <form
        :if={@editing?}
        phx-submit="save"
        phx-target={@myself}
        class="flex flex-col items-end gap-1"
      >
        <input type="hidden" name="row" value={@row.id} />
        <input type="hidden" name="column" value={@column.id} />
        <input
          type="text"
          name="value"
          value={@cell[:value] && to_string(@cell[:value])}
          class={["input input-xs w-28 text-right", @edit_error && "input-error"]}
          phx-mounted={Phoenix.LiveView.JS.focus()}
        />
        <span :if={@edit_error} class="text-xs text-error" data-edit-error>{@edit_error}</span>
        <div class="flex gap-1">
          <button type="submit" class="btn btn-primary btn-xs">{I18n.t("Save")}</button>
          <button type="button" class="btn btn-ghost btn-xs" phx-click="cancel" phx-target={@myself}>
            {I18n.t("Cancel")}
          </button>
        </div>
      </form>
      <button :if={!@editing? && @cell[:editable?]} type="button" data-editable>
        {fmt(@grid, @cell[:value])}
      </button>
      <span
        :if={!@editing? && !@cell[:editable?] && @reason}
        class="tooltip tooltip-left text-base-content/60"
        data-tip={@reason}
      >
        {fmt(@grid, @cell[:value])}
      </span>
      {if !@editing? && !@cell[:editable?] && !@reason, do: fmt(@grid, @cell[:value])}
      <div :if={@cell[:hint]} class="text-[0.65rem] leading-tight" data-hint>{@cell.hint}</div>
      <.item
        :for={item <- @items ++ @incoming}
        item={item}
        grid={@grid}
        pending?={Map.has_key?(@pending, to_string(item.id))}
        rejected={Map.get(@rejected, to_string(item.id))}
        actions={Map.get(@model.actions, to_string(item.id), [])}
        open_action={@open_action}
        action_error={@action_error}
        myself={@myself}
      />
    </td>
    """
  end

  defp item(assigns) do
    assigns =
      assign(assigns, :movable?, assigns.grid.move && Map.get(assigns.item, :movable?, true))

    ~H"""
    <div
      class={[
        "mt-1 rounded border border-base-300 bg-base-100 px-1 py-0.5 text-left text-xs",
        @movable? && "cursor-grab",
        @pending? && "opacity-50",
        @rejected && "border-error animate-pulse",
        tone(@item[:tone])
      ]}
      draggable={to_string(!!@movable?)}
      data-grid-item={@item.id}
      data-pending={@pending? && "true"}
      title={@item[:reason]}
    >
      <div class="flex items-center justify-between gap-2">
        <span>{@item.label}</span>
        <span :if={@item[:value]}>{fmt(@grid, @item.value)}</span>
      </div>
      <div :if={@rejected} class="text-error" data-rejected={@item.id}>{@rejected}</div>
      <div :if={!@movable? && @item[:reason]} class="text-base-content/60" data-item-reason>
        {@item.reason}
      </div>
      <div :if={@actions != []} class="mt-0.5 flex gap-1">
        <.action_button
          :for={{action, permission} <- @actions}
          class="btn btn-ghost btn-xs h-auto min-h-0 px-1"
          event="open_action"
          values={
            %{
              "phx-value-item" => @item.id,
              "phx-value-action" => action.name,
              "data-item-action" => "#{@item.id}|#{action.name}"
            }
          }
          permission={permission}
          myself={@myself}
        >
          {action.label}
        </.action_button>
      </div>
      <.action_form
        :if={@open_action && elem(@open_action, 0) == to_string(@item.id)}
        item={@item}
        action={Enum.find(@grid.item_actions, &(to_string(&1.name) == elem(@open_action, 1)))}
        error={@action_error}
        myself={@myself}
      />
    </div>
    """
  end

  defp action_button(%{permission: {:disabled, reason}} = assigns) do
    assigns = assign(assigns, :reason, reason)

    ~H"""
    <Unavailable.tip reason={@reason}>
      <button type="button" class={@class} disabled data-disabled-reason={@reason} {@values}>
        {render_slot(@inner_block)}
      </button>
    </Unavailable.tip>
    """
  end

  defp action_button(assigns) do
    ~H"""
    <button type="button" class={@class} phx-click={@event} phx-target={@myself} {@values}>
      {render_slot(@inner_block)}
    </button>
    """
  end

  defp action_form(assigns) do
    ~H"""
    <form
      phx-submit="item_action"
      phx-target={@myself}
      class="mt-1 space-y-1"
      data-action-form={"#{@item.id}|#{@action.name}"}
    >
      <input type="hidden" name="item" value={@item.id} />
      <input type="hidden" name="action" value={@action.name} />
      <input
        :for={{name, opts} <- @action.inputs}
        type="text"
        name={"inputs[#{name}]"}
        placeholder={Keyword.get(opts, :label, name)}
        required={Keyword.get(opts, :required, false)}
        class={["input input-xs w-full", @error && "input-error"]}
      />
      <div :if={@error} class="text-error" data-action-error>{@error}</div>
      <div class="flex gap-1">
        <button type="submit" class="btn btn-primary btn-xs">{@action.label}</button>
        <button type="button" class="btn btn-ghost btn-xs" phx-click="cancel" phx-target={@myself}>
          {I18n.t("Cancel")}
        </button>
      </div>
    </form>
    """
  end

  defp incoming(_model, pending) when pending == %{}, do: %{}

  defp incoming(model, pending) do
    Enum.group_by(
      pending,
      fn {_id, target} -> target end,
      fn {id, _target} -> model.items |> Map.fetch!(id) |> elem(2) end
    )
  end

  defp fmt(%{format: {module, function}}, value), do: apply(module, function, [value])
  defp fmt(_grid, value), do: Grid.format(value)

  defp tone(:error), do: "bg-error/10 text-error"
  defp tone(:warning), do: "bg-warning/15"
  defp tone(:muted), do: "text-base-content/50"
  defp tone(:strong), do: "font-semibold"
  defp tone(:group), do: "bg-base-200/60 font-semibold"
  defp tone(_), do: nil
end
