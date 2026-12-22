defmodule AshSDUIDaisyUI.Semantic.RecordList do
  @moduledoc """
  `AshSDUI.RecordList@v1` as a daisyUI `table` with `fieldset` query
  controls, `skeleton` loading rows, a `hero` empty state, and a `join`
  pager. List state (query, sorting, filters, pagination) comes from
  `AshSDUI.Components.RecordList`; the events (`query`, `paginate`, `reset_query`)
  are the core contract, and sort headers are links (`CoreList.sort_path/2`).
  """

  use AshSDUIDaisyUI.Semantic, name: "AshSDUI.RecordList@v1"

  alias AshSDUI.Components.FieldValue
  alias AshSDUI.Components.RecordList, as: CoreList
  alias AshSDUIDaisyUI.Components.{Actions, DataDisplay, DataInput, Feedback}
  alias AshSDUIDaisyUI.Semantic.{EmptyState, IntentBar}

  def render(assigns) do
    assigns =
      defaults(assigns,
        records: [],
        fields: [],
        intents: [],
        ui: nil,
        view: nil,
        bindings: %{},
        state: nil,
        context: nil,
        url: nil,
        empty_title: "No records",
        empty_body: nil,
        class: nil
      )

    assigns = assign(assigns, CoreList.list_state(assigns))

    ~H"""
    <div class={["space-y-4", @class]} data-testid="record-list">
      <div :if={@loading? || @offline?} class="flex flex-wrap gap-2 text-sm">
        <DataDisplay.badge :if={@loading?} color="info" style="outline">Syncing</DataDisplay.badge>
        <DataDisplay.badge :if={@offline?} color="warning" style="outline">Offline</DataDisplay.badge>
      </div>

      <.query_controls :if={@query} query={@query} filter_fields={@filter_fields} />

      <%= cond do %>
        <% @records == [] and @loading? -> %>
          <DataDisplay.table>
            <tbody>
              <tr :for={_ <- 1..3}>
                <td colspan={@column_count}><Feedback.skeleton class="h-4 w-full" /></td>
              </tr>
            </tbody>
          </DataDisplay.table>
        <% @records == [] -> %>
          <EmptyState.render title={@empty_title} body={@empty_body} />
        <% true -> %>
          <DataDisplay.table>
            <thead>
              <tr :for={{line, n} <- Enum.with_index(@lines)}>
                <th :for={{field, span} <- line} colspan={span > 1 && span}>
                  <%= if @query && CoreList.sortable?(field, @query) do %>
                    <.link
                      patch={CoreList.sort_path(@query, field.name)}
                      data-action={"sort." <> to_string(field.name)}
                      class="inline-flex items-center gap-1 font-semibold"
                    >
                      <span>{field.label}</span>
                      <span class="text-xs opacity-50">{CoreList.sort_indicator(@query, field.name)}</span>
                    </.link>
                  <% else %>
                    {field.label}
                  <% end %>
                </th>
                <th :if={n == 0 && @reorder} rowspan={CoreList.rowspan(@lines)}></th>
                <th :if={n == 0 && @intents != []} rowspan={CoreList.rowspan(@lines)}></th>
              </tr>
            </thead>
            <tbody>
              <tr
                :for={{row, line, n} <- CoreList.table_rows(@records, @query, @lines)}
                data-line={CoreList.rowspan(@lines) && n + 1}
                data-depth={row.depth}
                data-archived={row.archived? && "true"}
                class={row.archived? && "opacity-60"}
              >
                <td :for={{{field, span}, index} <- Enum.with_index(line)} colspan={span > 1 && span}>
                  <CoreList.tree_cell row={row} first?={n == 0 and index == 0}>
                    <FieldValue.render subject={row.record} field={field} bindings={@bindings} />
                  </CoreList.tree_cell>
                </td>
                <td :if={n == 0 && @reorder} rowspan={CoreList.rowspan(@lines)}>
                  <CoreList.reorder_cell record={row.record} reorder={@reorder} />
                </td>
                <td :if={n == 0 && @intents != []} rowspan={CoreList.rowspan(@lines)} class="text-right">
                  <IntentBar.render
                    ui={@ui}
                    view={@view}
                    subject={row.record}
                    intents={@intents}
                    bindings={@bindings}
                    state={@state}
                    context={@context}
                    url={@url}
                    placement={:row}
                  />
                </td>
              </tr>
            </tbody>
          </DataDisplay.table>

          <.pager :if={CoreList.show_pagination?(@query, @records)} query={@query} record_count={length(@records)} />
      <% end %>
    </div>
    """
  end

  defp query_controls(assigns) do
    ~H"""
    <form phx-change="query" class="rounded-box border border-base-300 bg-base-100 p-4">
      <div class="grid gap-3 md:grid-cols-[minmax(0,2fr)_repeat(auto-fit,minmax(12rem,1fr))_auto] md:items-end">
        <DataInput.fieldset :if={AshSDUI.Query.searchable?(@query)} legend="Search">
          <DataInput.input name="search" value={@query.search || ""} placeholder="Search" class="w-full" />
        </DataInput.fieldset>

        <%= for field <- @filter_fields do %>
          <DataInput.fieldset legend={field.label || CoreList.labelize(field.name)}>
            <%= if CoreList.datetime_filter?(field) do %>
              <div class="grid grid-cols-2 gap-2">
                <DataInput.input
                  type="datetime-local"
                  name={"filters[#{field.name}][from]"}
                  value={range_value(@query, field, "from")}
                  aria-label="From"
                  step="60"
                  class="w-full"
                />
                <DataInput.input
                  type="datetime-local"
                  name={"filters[#{field.name}][to]"}
                  value={range_value(@query, field, "to")}
                  aria-label="To"
                  step="60"
                  class="w-full"
                />
              </div>
            <% else %>
              <DataInput.input
                name={"filters[#{field.name}]"}
                value={Map.get(@query.filters, field.name, "")}
                class="w-full"
              />
            <% end %>
          </DataInput.fieldset>
        <% end %>

        <div class="flex items-center gap-2 md:justify-end">
          <CoreList.archived_toggle query={@query} />
          <Actions.button style="ghost" size="sm" phx-click="reset_query">Reset</Actions.button>
        </div>
      </div>
    </form>
    """
  end

  defp range_value(query, field, bound) do
    query.filters |> Map.get(field.name, %{}) |> Map.get(bound, "")
  end

  defp pager(assigns) do
    {previous, next} = CoreList.page_offsets(assigns.query)
    assigns = assign(assigns, previous: previous, next: next)

    ~H"""
    <div class="flex items-center justify-between text-sm opacity-70">
      <span>Showing {CoreList.pagination_range(@query, @record_count)}</span>
      <div class="join">
        <Actions.button
          style="ghost"
          size="sm"
          class="join-item"
          phx-click="paginate"
          phx-value-offset={@previous}
          disabled={(@query.offset || 0) <= 0}
        >
          Previous
        </Actions.button>
        <Actions.button
          style="ghost"
          size="sm"
          class="join-item"
          phx-click="paginate"
          phx-value-offset={@next}
          disabled={@record_count < (@query.limit || 0)}
        >
          Next
        </Actions.button>
      </div>
    </div>
    """
  end
end
