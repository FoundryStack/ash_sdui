defmodule AshSDUI.Components.RecordList do
  @moduledoc """
  DaisyUI-backed generated list view for Ash records.
  """

  use Phoenix.Component
  alias AshSDUI.I18n
  alias AshSDUI.Query
  alias AshSDUI.Runtime.State

  def __ash_sdui_component_name__, do: "AshSDUI.RecordList@v1"
  def __ash_sdui_fragment__, do: ""
  def __ash_sdui_subject_types__, do: []

  attr(:records, :list, default: [])
  attr(:fields, :list, required: true)
  attr(:intents, :list, default: [])
  attr(:ui, :atom, default: nil)
  attr(:view, :any, default: nil)
  attr(:bindings, :map, default: %{})
  attr(:state, :any, default: nil)
  attr(:context, :any, default: nil)
  attr(:url, :string, default: nil, doc: "the screen's own address for row presses")
  attr(:empty_title, :string, default: nil)
  attr(:empty_body, :string, default: nil)
  attr(:class, :string, default: nil)
  attr(:totals, :map, default: %{}, doc: "Values of the totals row by field (FR-DS-53)")
  attr(:selectable?, :boolean, default: false, doc: "Rows carry a selection box (FR-DS-54)")

  def render(assigns) do
    assigns = assign(assigns, list_state(assigns))

    ~H"""
    <div class={["space-y-4", @class]}>
      <div :if={@loading? || @offline?} class="flex flex-wrap gap-2 text-sm">
        <span :if={@loading?} class="badge badge-info badge-outline">{I18n.t("Syncing")}</span>
        <span :if={@offline?} class="badge badge-warning badge-outline">{I18n.t("Offline")}</span>
      </div>

      <.query_controls :if={@query} query={@query} filter_fields={@filter_fields} />

      <%= if Enum.empty?(@records) do %>
        <%= if @loading? do %>
          <div class="overflow-x-auto rounded-box border border-base-300 bg-base-100">
            <table class="table">
              <tbody>
                <tr :for={_ <- 1..3}>
                  <td colspan={@column_count}>
                    <div class="skeleton h-4 w-full"></div>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        <% else %>
          <AshSDUI.Components.EmptyState.render
            title={@empty_title || I18n.t("No records")}
            body={@empty_body}
          />
        <% end %>
      <% else %>
        <div class="overflow-x-auto rounded-box border border-base-300 bg-base-100">
          <table class="table">
            <thead>
              <tr :for={{line, n} <- Enum.with_index(@lines)}>
                <%= for {field, span} <- line do %>
                  <th colspan={span > 1 && span}>
                    <%= if @query && sortable?(field, @query) do %>
                      <.link
                        patch={sort_path(@query, field.name)}
                        data-action={"sort." <> to_string(field.name)}
                        class="inline-flex items-center gap-1 font-semibold"
                      >
                        <span>{field.label}</span>
                        <span class="text-xs text-base-content/45">
                          {sort_indicator(@query, field.name)}
                        </span>
                      </.link>
                    <% else %>
                      {field.label}
                    <% end %>
                  </th>
                <% end %>
                <th :if={n == 0 && @selectable?} rowspan={rowspan(@lines)}></th>
                <th :if={n == 0 && @reorder} rowspan={rowspan(@lines)}></th>
                <th :if={n == 0 && @intents != []} rowspan={rowspan(@lines)}></th>
              </tr>
            </thead>
            <tbody>
              <%= for {row, line, n} <- table_rows(@records, @query, @lines) do %>
                <tr
                  data-line={rowspan(@lines) && n + 1}
                  data-depth={row.depth}
                  data-archived={row.archived? && "true"}
                  class={row.archived? && "opacity-60"}
                >
                  <td :if={n == 0 && @selectable?} rowspan={rowspan(@lines)}>
                    <.select_box record={row.record} state={@state} />
                  </td>
                  <%= for {{field, span}, index} <- Enum.with_index(line) do %>
                    <td colspan={span > 1 && span}>
                      <.tree_cell row={row} first?={n == 0 and index == 0}>
                        <AshSDUI.Components.FieldValue.render
                          subject={row.record}
                          field={field}
                          bindings={@bindings}
                        />
                      </.tree_cell>
                    </td>
                  <% end %>
                  <td :if={n == 0 && @reorder} rowspan={rowspan(@lines)}>
                    <.reorder_cell record={row.record} reorder={@reorder} />
                  </td>
                  <td :if={n == 0 && @intents != []} rowspan={rowspan(@lines)} class="text-right">
                    <AshSDUI.Components.IntentBar.render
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
              <% end %>
            </tbody>
            <tfoot :if={@totals != %{}}>
              <tr data-totals>
                <td :if={@selectable?}></td>
                <td :for={{field, span} <- hd(@lines)} colspan={span > 1 && span}>
                  <AshSDUI.Components.FieldValue.render
                    :if={Map.has_key?(@totals, field.name)}
                    subject={@totals}
                    field={field}
                    bindings={%{}}
                  />
                </td>
                <td :if={@reorder}></td>
                <td :if={@intents != []}></td>
              </tr>
            </tfoot>
          </table>
        </div>

        <.keyset_pagination :if={Query.keyset?(@query)} query={@query} records={@records} />
        <.pagination
          :if={!Query.keyset?(@query) && show_pagination?(@query, @records)}
          query={@query}
          record_count={length(@records)}
        />
      <% end %>
    </div>
    """
  end

  @type row :: %{
          record: struct,
          depth: non_neg_integer,
          tree?: boolean,
          toggle: :expanded | :collapsed | nil,
          archived?: boolean
        }

  @doc """
  The rows of a list in display order. Without a tree every record is a row of depth 0. A
  tree (`view :index, tree: [...]`) puts children under their parent with a depth; read level
  by level, a row offers a toggle when it has children, and rows whose parent is not shown
  are left out. A searched or filtered tree is flat. `archived?` marks a row to mute
  (`Query.archived?/2`).
  """
  @spec rows([struct], Query.t() | nil) :: [row]
  def rows(records, query) do
    records
    |> layout_rows(query)
    |> Enum.map(&Map.put(&1, :archived?, Query.archived?(query, &1.record)))
  end

  defp layout_rows(records, %Query{tree: %{parent: parent}} = query) do
    if query.tree.expanded == :all or Query.by_level?(query),
      do: tree_rows(records, parent, query),
      else: flat_rows(records)
  end

  defp layout_rows(records, _query), do: flat_rows(records)

  defp flat_rows(records),
    do: Enum.map(records, &%{record: &1, depth: 0, tree?: false, toggle: nil})

  defp tree_rows(records, parent, query) do
    by_level? = Query.by_level?(query)
    ids = MapSet.new(records, &record_id/1)
    children = Enum.group_by(records, &(&1 |> Map.get(parent) |> id_string()))

    roots =
      Enum.filter(records, fn record ->
        parent_id = record |> Map.get(parent) |> id_string()
        is_nil(parent_id) or (not by_level? and not MapSet.member?(ids, parent_id))
      end)

    walk(roots, 0, children, by_level?, query.expanded)
  end

  defp walk(records, depth, children, by_level?, expanded) do
    Enum.flat_map(records, fn record ->
      id = record_id(record)
      kids = Map.get(children, id, [])
      open? = not by_level? or id in expanded

      toggle =
        cond do
          not by_level? -> nil
          open? -> :expanded
          kids != [] or children?(record) -> :collapsed
          true -> nil
        end

      row = %{record: record, depth: depth, tree?: true, toggle: toggle}
      if open?, do: [row | walk(kids, depth + 1, children, by_level?, expanded)], else: [row]
    end)
  end

  defp record_id(record), do: record |> Map.get(primary_key(record)) |> id_string()

  defp primary_key(%module{}) do
    if Ash.Resource.Info.resource?(module),
      do: module |> Ash.Resource.Info.primary_key() |> List.first(),
      else: :id
  end

  defp primary_key(_record), do: :id

  defp children?(record), do: (Map.get(record, :__metadata__) || %{})[:ash_sdui_children?] == true

  defp id_string(nil), do: nil
  defp id_string(id), do: to_string(id)

  attr(:row, :map, required: true)
  attr(:first?, :boolean, default: true)
  slot(:inner_block, required: true)

  @doc "A list cell; the first cell of a tree row carries the indent and the expand toggle."
  def tree_cell(%{first?: true, row: %{tree?: true}} = assigns) do
    ~H"""
    <div class="flex items-center gap-1" style={"padding-left: #{@row.depth * 1.25}rem"}>
      <button
        :if={@row.toggle}
        type="button"
        phx-click="tree_toggle"
        phx-value-id={record_id(@row.record)}
        aria-expanded={to_string(@row.toggle == :expanded)}
        aria-label={if(@row.toggle == :expanded, do: I18n.t("Collapse"), else: I18n.t("Expand"))}
        data-action="tree.toggle"
        class="btn btn-ghost btn-xs"
      >
        {if @row.toggle == :expanded, do: "▾", else: "▸"}
      </button>
      <span :if={is_nil(@row.toggle)} class="inline-block w-6"></span>
      {render_slot(@inner_block)}
    </div>
    """
  end

  def tree_cell(assigns), do: ~H"{render_slot(@inner_block)}"

  @doc """
  The move-control state of a list (FR-DS-44): the view's `reorder:` with the first and last
  movable row of the page, or nil when the view has none or the actor may not reorder.
  """
  def reorder(%{assigns: %{reorder: %{} = reorder}}, records) do
    movable = for record <- records, not fixed?(record, reorder), do: record_id(record)
    Map.merge(reorder, %{first: List.first(movable), last: List.last(movable)})
  end

  def reorder(_view, _records), do: nil

  attr(:record, :any, required: true)
  attr(:reorder, :map, required: true)

  @doc "Move up and move down controls of a row; a fixed row keeps its place and has none."
  def reorder_cell(assigns) do
    assigns =
      assign(assigns,
        id: record_id(assigns.record),
        fixed?: fixed?(assigns.record, assigns.reorder)
      )

    ~H"""
    <span :if={@fixed?} data-fixed={@id}></span>
    <span :if={!@fixed?} class="join">
      <button
        :for={
          {to, edge, label, sign} <- [
            {"up", @reorder.first, I18n.t("Move up"), "↑"},
            {"down", @reorder.last, I18n.t("Move down"), "↓"}
          ]
        }
        type="button"
        phx-click="reorder"
        phx-value-id={@id}
        phx-value-to={to}
        data-action={"reorder." <> to}
        aria-label={label}
        disabled={@id == edge}
        class="btn btn-ghost btn-xs join-item"
      >
        {sign}
      </button>
    </span>
    """
  end

  defp fixed?(record, %{fixed: fixed}) when is_atom(fixed), do: Map.get(record, fixed) == true
  defp fixed?(_record, _reorder), do: false

  attr(:query, :any, required: true)
  attr(:class, :string, default: "btn btn-ghost btn-sm")

  @doc """
  The show-archived toggle of a list whose query has an `archived` schema: a link to the same
  list with `archived=` flipped, so it works without scripts.
  """
  def archived_toggle(%{query: %Query{archived: %{toggle: true}}} = assigns) do
    ~H"""
    <.link
      patch={archived_path(@query)}
      data-action="archived.toggle"
      aria-pressed={to_string(@query.show_archived?)}
      class={[@class, @query.show_archived? && "btn-active"]}
    >
      {I18n.t("Show archived")}
    </.link>
    """
  end

  def archived_toggle(assigns), do: ~H""

  attr(:query, :any, required: true)
  attr(:filter_fields, :list, required: true)

  defp query_controls(assigns) do
    ~H"""
    <form phx-change="query" class="rounded-box border border-base-300 bg-base-100 p-4">
      <div class="grid gap-3 md:grid-cols-[minmax(0,2fr)_repeat(auto-fit,minmax(12rem,1fr))_auto] md:items-end">
        <label :if={AshSDUI.Query.searchable?(@query)} class="form-control">
          <span class="label-text text-sm font-medium">{I18n.t("Search")}</span>
          <input
            type="text"
            name="search"
            value={@query.search || ""}
            placeholder={I18n.t("Search")}
            class="input input-bordered w-full"
          />
        </label>

        <%= for field <- @filter_fields do %>
          <%= if datetime_filter?(field) do %>
            <div class="form-control">
              <span class="label-text text-sm font-medium">
                {field.label || labelize(field.name)}
              </span>
              <div class="grid grid-cols-2 gap-2">
                <label class="form-control">
                  <span class="label-text text-xs text-base-content/60">{I18n.t("From")}</span>
                  <input
                    type="datetime-local"
                    name={"filters[#{field.name}][from]"}
                    value={Map.get(Map.get(@query.filters, field.name, %{}), "from", "")}
                    class="input input-bordered w-full"
                    step="60"
                  />
                </label>
                <label class="form-control">
                  <span class="label-text text-xs text-base-content/60">{I18n.t("To")}</span>
                  <input
                    type="datetime-local"
                    name={"filters[#{field.name}][to]"}
                    value={Map.get(Map.get(@query.filters, field.name, %{}), "to", "")}
                    class="input input-bordered w-full"
                    step="60"
                  />
                </label>
              </div>
            </div>
          <% else %>
            <label class="form-control">
              <span class="label-text text-sm font-medium">
                {field.label || labelize(field.name)}
              </span>
              <input
                type="text"
                name={"filters[#{field.name}]"}
                value={Map.get(@query.filters, field.name, "")}
                class="input input-bordered w-full"
              />
            </label>
          <% end %>
        <% end %>

        <div class="flex items-center gap-2 md:justify-end">
          <.archived_toggle query={@query} />
          <button type="button" phx-click="reset_query" class="btn btn-ghost btn-sm">
            {I18n.t("Reset")}
          </button>
        </div>
      </div>
    </form>
    """
  end

  attr(:record, :any, required: true)
  attr(:state, :any, default: nil)

  # A row's selection box; its click adds or removes the row (the `select` event).
  defp select_box(assigns) do
    assigns =
      assign(assigns,
        id: record_id(assigns.record),
        selected: Enum.map((assigns.state && assigns.state.selected) || [], &to_string/1)
      )

    ~H"""
    <input
      type="checkbox"
      class="checkbox checkbox-sm"
      name="ids[]"
      value={@id}
      form="ash-sdui-bulk"
      phx-click="select"
      phx-value-operation={if(@id in @selected, do: "remove", else: "add")}
      phx-value-id={@id}
      checked={@id in @selected}
      aria-label={I18n.t("Select")}
      data-action="row.select"
    />
    """
  end

  attr(:query, :any, required: true)
  attr(:records, :list, required: true)

  # Paging by key (FR-DS-51): plain links carrying the cursor, so they work without scripts.
  defp keyset_pagination(assigns) do
    assigns = assign(assigns, :next, Query.next_cursor(assigns.query, assigns.records))

    ~H"""
    <div :if={@query.after || @next} class="join" data-paging="keyset">
      <.link
        :if={@query.after}
        patch={page_path(@query, nil)}
        class="btn btn-sm join-item"
        data-action="page.first"
      >
        {I18n.t("First page")}
      </.link>
      <.link
        :if={@next}
        patch={page_path(@query, @next)}
        class="btn btn-sm join-item"
        data-action="page.next"
      >
        {I18n.t("Show more")}
      </.link>
    </div>
    """
  end

  @doc "The relative URL of the list page after `cursor` (nil: the first page)."
  def page_path(query, cursor), do: relative_path(%{query | after: cursor})

  @doc """
  The relative URL of the list sorted next by `field` (`AshSDUI.Query.next_sort/3`), from its
  first page: the `href` of a sort header that works without scripts.
  """
  @spec sort_path(Query.t(), atom | String.t()) :: String.t()
  def sort_path(query, field),
    do: relative_path(Query.update(query, :sort, %{"sort" => Query.next_sort(query, field)}))

  @doc "The relative URL of the list with archived records shown or hidden."
  @spec archived_path(Query.t()) :: String.t()
  def archived_path(query), do: relative_path(Query.toggle_archived(query))

  defp relative_path(query) do
    case Query.merge_path("", query, query.params) do
      "" -> "?"
      path -> path
    end
  end

  attr(:query, :any, required: true)
  attr(:record_count, :integer, required: true)

  # Paging by offset: plain links carrying `offset=`, so they work without scripts. A list
  # that would page by key says why it pages by offset here (FR-DS-51).
  defp pagination(assigns) do
    {previous, next} = page_offsets(assigns.query)

    assigns =
      assign(assigns,
        previous: if((assigns.query.offset || 0) > 0, do: offset_path(assigns.query, previous)),
        next:
          if(assigns.record_count >= (assigns.query.limit || 0),
            do: offset_path(assigns.query, next)
          )
      )

    ~H"""
    <div class="flex flex-col gap-1 text-sm text-base-content/70" data-paging="offset">
      <p :if={Query.offset_paged?(@query)} role="note" data-paging-note="offset">
        {I18n.t(
          "Sorted by a computed column: pages count rows by position, so a row added or removed meanwhile can repeat or be skipped."
        )}
      </p>
      <div class="flex items-center justify-between">
        <span>
          Showing {pagination_range(@query, @record_count)}
        </span>
        <div class="flex items-center gap-2">
          <.page_link path={@previous} action="page.previous">{I18n.t("Previous")}</.page_link>
          <.page_link path={@next} action="page.next">{I18n.t("Next")}</.page_link>
        </div>
      </div>
    </div>
    """
  end

  attr(:path, :string, default: nil)
  attr(:action, :string, required: true)
  slot(:inner_block, required: true)

  defp page_link(%{path: nil} = assigns) do
    ~H"""
    <span class="btn btn-ghost btn-sm btn-disabled" aria-disabled="true" data-action={@action}>
      {render_slot(@inner_block)}
    </span>
    """
  end

  defp page_link(assigns) do
    ~H"""
    <.link patch={@path} class="btn btn-ghost btn-sm" data-action={@action}>
      {render_slot(@inner_block)}
    </.link>
    """
  end

  @doc "The relative URL of the list page at `offset` (0: the first page)."
  @spec offset_path(Query.t(), non_neg_integer) :: String.t()
  def offset_path(query, offset),
    do: relative_path(%{query | offset: if(offset > 0, do: offset), after: nil})

  @doc """
  Derived list state shared by every RecordList renderer: `query`,
  `loading?`, `offline?`, `column_count`, and `filter_fields`.
  """
  def list_state(assigns) do
    state = assigns[:state]
    query = state && state.query
    fields = assigns[:fields] || []
    intents = assigns[:intents] || []

    %{
      query: query,
      loading?: State.pending_count(state) > 0,
      offline?: State.offline?(state),
      column_count: length(fields) + if(intents != [], do: 1, else: 0),
      filter_fields: filter_fields(fields, query),
      lines: lines(assigns[:view], fields),
      reorder: reorder(assigns[:view], assigns[:records] || [])
    }
  end

  @doc """
  The table rows of one list row, each a list of `{field, colspan}`: one row of every field, or
  one per list of names in the view's `lines:` (FR-DS-50), a shorter line's last cell spanning
  the rest.
  """
  def lines(%{assigns: %{lines: [_ | _] = lines}}, fields) do
    by_name = Map.new(fields, &{&1.name, &1})

    lines =
      for names <- lines,
          line <- [Enum.flat_map(names, &List.wrap(by_name[&1]))],
          line != [],
          do: line

    width = lines |> Enum.map(&length/1) |> Enum.max(fn -> 0 end)

    Enum.map(lines, fn line ->
      {head, [last]} = Enum.split(line, -1)
      Enum.map(head, &{&1, 1}) ++ [{last, width - length(line) + 1}]
    end)
  end

  def lines(_view, fields), do: [Enum.map(fields, &{&1, 1})]

  @doc "Every table row of a list: `{row, line, n}`, one per line of each row (`lines/2`)."
  def table_rows(records, query, lines),
    do: for(row <- rows(records, query), {line, n} <- Enum.with_index(lines), do: {row, line, n})

  @doc "The rowspan of a cell beside a row drawn on several lines; nil for one line."
  def rowspan([_, _ | _] = lines), do: length(lines)
  def rowspan(_lines), do: nil

  @doc "Offsets for the previous and next page buttons."
  def page_offsets(query) do
    offset = query.offset || 0
    limit = query.limit || 0
    {max(offset - limit, 0), offset + limit}
  end

  def sortable?(field, nil), do: Map.get(field, :sortable?, false)

  def sortable?(field, query) do
    Map.get(field, :sortable?, false) or Map.get(field, :name) in (query.sort_fields || [])
  end

  def datetime_filter?(field) do
    Map.get(field, :type) in [:utc_datetime, :date, Ash.Type.UtcDatetime] or
      Map.get(field, :widget) == :datetime
  end

  def sort_indicator(nil, _field), do: ""
  def sort_indicator(%{sort: [{field, :desc} | _]}, field), do: I18n.t("DESC")
  def sort_indicator(%{sort: [{field, _} | _]}, field), do: I18n.t("ASC")
  def sort_indicator(_, _field), do: ""

  def show_pagination?(nil, _records), do: false
  def show_pagination?(%{limit: nil, default_limit: nil}, _records), do: false
  def show_pagination?(_, _records), do: true

  def pagination_range(query, record_count) do
    offset = query.offset || 0

    case record_count do
      0 -> "0 records"
      count -> "#{offset + 1}-#{offset + count}"
    end
  end

  def labelize(field) do
    field
    |> Atom.to_string()
    |> String.replace("_", " ")
    |> String.capitalize()
  end

  defp filter_fields(_fields, nil), do: []

  defp filter_fields(fields, query) do
    allowed = MapSet.new(query.filter_fields || [])

    fields
    |> Enum.filter(&MapSet.member?(allowed, &1.name))
    |> Enum.sort_by(& &1.order)
  end
end
