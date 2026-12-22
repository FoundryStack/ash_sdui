defmodule AshSDUI.Components.LineItems do
  @moduledoc """
  Editable line items table for a `ui_nested_form ... style: :line_items` relationship.

  Options (`line_items:` on `ui_nested_form`):

    * `compute: {Mod, :fun}` - called with `(row_form, parent_form)` (AshPhoenix
      forms); returns a map of computed column values for the row.
    * `computed: [amount: "Amount"]` - computed columns and their labels.
    * `totals: [:amount]` - columns summed in the footer.
    * `bulk: [:warehouse_id]` - fields that can be set on all selected rows.
    * `paste: [:sku, :quantity]` and `paste_lookup: {Mod, :fun}` - TSV paste
      columns and the lookup turning a row map into line params.
    * `editable_when: rule` - list-level rule, see `AshSDUI.FieldRules`.
    * `hook: "Name"` - optional `phx-hook` on the section element.

  Events are handled by `AshSDUI.LiveResource.LineItemsEvents`. Enter in a
  cell of the last row adds a line, cell edits and removals can be undone, and
  `line_items_paste_cells` spreads tab separated text from a cell across rows
  and columns. Rows carry `data-row`, cells `data-col` and the section
  `data-line-items`, so a client hook set with `hook:` can move focus with
  arrow keys and push undo and paste events (see the demo's
  `AshSDUILineItemsKeys`).
  """

  use Phoenix.Component

  alias AshSDUI.Components.FieldInput
  alias AshSDUI.FieldRules
  alias AshSDUI.I18n

  attr(:form, :any, required: true)
  attr(:nested_form, :map, required: true)
  attr(:context, :any, default: nil)
  attr(:line_items_state, :map, default: %{})

  def render(assigns) do
    nested_form = assigns.nested_form
    config = nested_form.line_items || []
    parent = assigns.form.source
    name = nested_form.name
    state = Map.get(assigns.line_items_state, name, %{})
    scope = %{form: parent, parent: parent, context: assigns.context}
    {editable?, reason, columns} = columns(nested_form, parent, assigns.context)

    rows = child_forms(parent, name)
    computed = Keyword.get(config, :computed, [])
    row_values = Enum.map(rows, &compute(config[:compute], &1, parent))

    assigns =
      assigns
      |> assign(:id, "line-items-#{name}")
      |> assign(:name, name)
      |> assign(:config, config)
      |> assign(:editable?, editable?)
      |> assign(:reason, reason)
      |> assign(:columns, columns)
      |> assign(:computed, computed)
      |> assign(:row_values, row_values)
      |> assign(:last_index, length(rows) - 1)
      |> assign(:totals, totals(config[:totals] || [], rows, row_values))
      |> assign(:selected, Map.get(state, :selected, []))
      |> assign(:undo?, Map.get(state, :undo, []) != [])
      |> assign(:report, Map.get(state, :report, []))
      |> assign(
        :bulk_fields,
        Enum.filter(columns, &(&1.name in (config[:bulk] || []) and not &1.readonly?))
      )
      |> assign(:scope, scope)

    ~H"""
    <section
      id={@id}
      class="space-y-3 rounded-box border border-base-300 bg-base-100 p-4"
      phx-hook={@config[:hook]}
      data-line-items={@name}
    >
      <div class="flex flex-wrap items-center justify-between gap-2">
        <h3 class="text-sm font-semibold">{@nested_form.label}</h3>
        <div class="flex items-center gap-2">
          <span :if={!@editable? && @reason} class="badge badge-warning" data-testid={"#{@id}-locked"}>
            {@reason}
          </span>
          <button
            :if={@undo?}
            type="button"
            id={"#{@id}-undo"}
            class="btn btn-ghost btn-sm"
            phx-click="line_items_undo"
            phx-value-line_items={@name}
          >
            {I18n.t("Undo")}
          </button>
          <button
            :if={@editable? && @nested_form.allow_add?}
            type="button"
            id={"#{@id}-add"}
            class="btn btn-outline btn-sm"
            phx-click="line_items_add"
            phx-value-line_items={@name}
          >
            {I18n.t("Add line")}
          </button>
        </div>
      </div>

      <div
        :if={@editable? && @selected != []}
        class="flex flex-wrap items-end gap-2 rounded-box bg-base-200 p-2"
        id={"#{@id}-bulk"}
      >
        <span class="text-sm">
          {I18n.tn("%{count} selected", "%{count} selected", length(@selected))}
        </span>
        <label :for={field <- @bulk_fields} class="flex flex-col text-xs">
          {field.label}
          <FieldInput.render
            form={Phoenix.Component.to_form(%{}, as: "ash_sdui_bulk[#{@name}]")}
            field={%{field | prompt: I18n.t("Set %{label}", label: field.label)}}
            class="input-sm select-sm"
            input_attrs={[{"phx-change", "line_items_bulk"}, {"phx-debounce", "blur"}]}
          />
        </label>
        <button
          type="button"
          id={"#{@id}-bulk-delete"}
          class="btn btn-error btn-outline btn-sm"
          phx-click="line_items_bulk_delete"
          phx-value-line_items={@name}
        >
          {I18n.t("Delete selected")}
        </button>
      </div>

      <div class="overflow-x-auto">
        <table class="table table-sm">
          <thead>
            <tr>
              <th></th>
              <th :for={field <- @columns}>{field.label}{if field.required, do: " *"}</th>
              <th :for={{col, label} <- @computed} class="text-right" data-col={col}>{label}</th>
              <th></th>
            </tr>
          </thead>
          <tbody>
            <.inputs_for :let={row} field={@form[@name]} skip_hidden>
              <tr id={"#{@id}-row-#{row.index}"} data-row={row.index}>
                <td>
                  <input
                    :for={{key, value} <- row.hidden}
                    type="hidden"
                    name={"#{row.name}[#{key}]"}
                    value={hidden_value(value)}
                  />
                  <input
                    type="checkbox"
                    id={"#{@id}-select-#{row.index}"}
                    class="checkbox checkbox-sm"
                    checked={row.index in @selected}
                    phx-click="line_items_select"
                    phx-value-line_items={@name}
                    phx-value-index={row.index}
                  />
                </td>
                <td :for={field <- cell_fields(@columns, row.source, @scope)} class="min-w-24">
                  <FieldInput.render
                    form={row}
                    field={field}
                    class="input-sm select-sm"
                    input_attrs={[
                      {"phx-keydown", "line_items_key"},
                      {"phx-key", "Enter"},
                      {"phx-value-line_items", @name},
                      {"phx-value-index", row.index},
                      {"data-col", field.name}
                    ]}
                  />
                  <p :for={error <- row[field.name].errors} class="text-error text-xs">
                    {AshSDUI.Components.RecordForm.translate_error(error)}
                  </p>
                </td>
                <td :for={{col, _label} <- @computed} class="text-right tabular-nums" data-col={col}>
                  {format(Map.get(Enum.at(@row_values, row.index) || %{}, col))}
                </td>
                <td>
                  <button
                    :if={@editable? && @nested_form.allow_remove?}
                    type="button"
                    id={"#{@id}-remove-#{row.index}"}
                    class="btn btn-ghost btn-xs text-error"
                    phx-click="line_items_remove"
                    phx-value-line_items={@name}
                    phx-value-index={row.index}
                    aria-label={I18n.t("Remove line")}
                  >
                    &times;
                  </button>
                </td>
              </tr>
            </.inputs_for>
          </tbody>
          <tfoot :if={@totals != %{}}>
            <tr id={"#{@id}-totals"}>
              <td></td>
              <td :for={field <- @columns} class="text-right tabular-nums" data-col={field.name}>
                {format(Map.get(@totals, field.name))}
              </td>
              <td
                :for={{col, _label} <- @computed}
                class="text-right font-semibold tabular-nums"
                data-col={col}
              >
                {format(Map.get(@totals, col))}
              </td>
              <td></td>
            </tr>
          </tfoot>
        </table>
      </div>

      <div :if={@editable? && @config[:paste]} class="space-y-2">
        <label class="text-xs text-base-content/70" for={"#{@id}-paste"}>
          {I18n.t("Paste rows (%{columns}), tab separated",
            columns: Enum.map_join(@config[:paste], ", ", &to_string/1)
          )}
        </label>
        <textarea
          id={"#{@id}-paste"}
          name={"ash_sdui_paste[#{@name}]"}
          class="textarea textarea-bordered textarea-sm w-full"
          rows="2"
          phx-change="line_items_paste"
          phx-debounce="blur"
        ></textarea>
        <div :for={message <- @report} role="alert" class="alert alert-warning py-1 text-sm">
          {message}
        </div>
      </div>
    </section>
    """
  end

  def child_forms(parent, name) do
    case parent do
      %{forms: forms} when is_map(forms) -> List.wrap(Map.get(forms, name))
      _ -> []
    end
  end

  def compute(nil, _row, _parent), do: %{}
  def compute({mod, fun}, row, parent), do: apply(mod, fun, [row, parent]) || %{}

  @doc """
  The visible columns of a line items form with line-level and field rules
  applied: `{editable?, reason, columns}`.
  """
  def columns(nested_form, parent, context) do
    scope = %{form: parent, parent: parent, context: context}
    config = nested_form.line_items || []

    {editable?, reason} =
      FieldRules.editable(config[:editable_when], %{name: nested_form.name}, scope)

    columns =
      nested_form.fields
      |> FieldRules.apply(scope)
      |> Enum.map(fn field ->
        if editable?,
          do: field,
          else: %{field | readonly?: true, readonly_reason: reason}
      end)

    {editable?, reason, columns}
  end

  @doc "Columns for one row form: per-row `editable_when` rules and the options the row holds."
  def cell_fields(columns, row_source, scope) do
    row_scope = Map.put(scope, :form, row_source)

    Enum.map(columns, fn column ->
      field = AshSDUI.Form.row_field(column, row_source.data)

      if field.readonly? do
        field
      else
        {editable?, reason} = FieldRules.editable(field.editable_when, field, row_scope)
        %{field | readonly?: not editable?, readonly_reason: reason}
      end
    end)
  end

  defp totals([], _rows, _values), do: %{}

  defp totals(columns, rows, values) do
    Map.new(columns, fn col ->
      sum =
        rows
        |> Enum.zip(values)
        |> Enum.reduce(Decimal.new(0), fn {row, computed}, acc ->
          case decimal(Map.get(computed, col, value(row, col))) do
            nil -> acc
            value -> Decimal.add(acc, value)
          end
        end)

      {col, sum}
    end)
  end

  defp value(row, field) do
    Module.concat([AshPhoenix, Form]).value(row, field)
  rescue
    _ -> nil
  end

  defp decimal(nil), do: nil
  defp decimal(%Decimal{} = value), do: value
  defp decimal(value) when is_integer(value), do: Decimal.new(value)
  defp decimal(value) when is_float(value), do: Decimal.from_float(value)

  defp decimal(value) when is_binary(value) do
    case Decimal.parse(value) do
      {decimal, ""} -> decimal
      _ -> nil
    end
  end

  defp decimal(_value), do: nil

  defp format(nil), do: ""
  defp format(%Decimal{} = value), do: value |> Decimal.round(2) |> Decimal.to_string(:normal)
  defp format(value), do: to_string(value)

  defp hidden_value(value) when is_list(value), do: Enum.join(value, ",")
  defp hidden_value(value), do: value
end
