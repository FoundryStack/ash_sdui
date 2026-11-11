defmodule AshSDUI.LiveResource.LineItemsEvents do
  @moduledoc """
  Server events for `AshSDUI.Components.LineItems`: add, remove, undo of
  removals and cell edits, selection, bulk edit, TSV paste into new rows or
  onto a cell, and Enter on the last row.
  """

  import Phoenix.Component, only: [assign: 3, to_form: 1]

  alias AshSDUI.I18n
  alias AshSDUI.LiveResource.Runtime

  def handle("line_items_add", params, socket) do
    with_items(socket, params, fn socket, items ->
      put_form(socket, form_module().add_form(ash_form(socket), path(socket, items)))
    end)
  end

  def handle("line_items_key", %{"key" => "Enter"} = params, socket) do
    with_items(socket, params, fn socket, items ->
      if index(params) == length(rows(socket, items)) - 1 do
        put_form(socket, form_module().add_form(ash_form(socket), path(socket, items)))
      else
        socket
      end
    end)
  end

  def handle("line_items_remove", params, socket) do
    with_items(socket, params, fn socket, items ->
      socket
      |> remove_rows(items, [index(params)])
      |> update_state(items, &Map.put(&1, :selected, []))
    end)
  end

  def handle("line_items_bulk_delete", params, socket) do
    with_items(socket, params, fn socket, items ->
      selected = get_state(socket, items, :selected, [])

      socket
      |> remove_rows(items, selected)
      |> update_state(items, &Map.put(&1, :selected, []))
    end)
  end

  def handle("line_items_undo", params, socket) do
    with_items(socket, params, fn socket, items ->
      case get_state(socket, items, :undo, []) do
        [] ->
          socket

        [%{kind: :edit} = edit | rest] ->
          socket
          |> restore_edit(items, edit)
          |> update_state(items, &Map.put(&1, :undo, rest))

        [batch | rest] ->
          socket
          |> restore_rows(items, batch)
          |> update_state(items, &Map.put(&1, :undo, rest))
      end
    end)
  end

  def handle("line_items_select", params, socket) do
    with_items(socket, params, fn socket, items ->
      index = index(params)

      update_state(socket, items, fn state ->
        selected = Map.get(state, :selected, [])

        if index in selected,
          do: Map.put(state, :selected, List.delete(selected, index)),
          else: Map.put(state, :selected, Enum.sort([index | selected]))
      end)
    end)
  end

  def handle("line_items_bulk", %{"ash_sdui_bulk" => bulk}, socket) do
    Enum.reduce(bulk, socket, fn {items_name, values}, socket ->
      with_items(socket, %{"line_items" => items_name}, fn socket, items ->
        values = Map.reject(values, fn {_key, value} -> value in [nil, ""] end)
        selected = get_state(socket, items, :selected, [])

        update_rows_params(socket, items, fn rows ->
          Map.new(rows, fn {key, row} ->
            if String.to_integer(key) in selected,
              do: {key, Map.merge(row, values)},
              else: {key, row}
          end)
        end)
      end)
    end)
  end

  def handle("line_items_paste", %{"ash_sdui_paste" => pasted}, socket) do
    Enum.reduce(pasted, socket, fn {items_name, text}, socket ->
      with_items(socket, %{"line_items" => items_name}, fn socket, items ->
        paste(socket, items, text)
      end)
    end)
  end

  def handle("line_items_paste_cells", %{"text" => text, "col" => col} = params, socket) do
    with_items(socket, params, fn socket, items ->
      paste_cells(socket, items, index(params), col, text)
    end)
  end

  def handle(_event, _params, socket), do: socket

  @doc """
  Records an undo step for a validate event whose `_target` is a line items
  cell. Consecutive edits of one cell share a step. Call it before the new
  form is assigned.
  """
  def track_edit(socket, %{"_target" => [_form, name, index, key | _]}) do
    with_items(socket, %{"line_items" => name}, fn socket, items ->
      cell = {index, key}

      case get_state(socket, items, :undo, []) do
        [%{kind: :edit, cell: ^cell} | _] -> socket
        _undo -> push_edit(socket, items, cell)
      end
    end)
  end

  def track_edit(socket, _params), do: socket

  defp push_edit(socket, items, cell) do
    edit = %{
      kind: :edit,
      cell: cell,
      rows: rows_snapshot(socket, items),
      count: length(rows(socket, items))
    }

    update_state(socket, items, &Map.update(&1, :undo, [edit], fn undo -> [edit | undo] end))
  end

  defp restore_edit(socket, items, %{rows: rows, count: count}) do
    form =
      socket
      |> rows(items)
      |> length()
      |> Kernel.-(1)
      |> Range.new(count, -1)
      |> Enum.reduce(ash_form(socket), fn index, form ->
        form_module().remove_form(form, path(socket, items) <> "[#{index}]")
      end)

    socket
    |> put_form(form)
    |> update_rows_params(items, fn _rows -> rows end)
  end

  defp paste_cells(socket, items, index, col, text) do
    {editable?, _reason, columns} = columns(socket, items)

    names = Enum.map(columns, &to_string(&1.name))

    case {editable?, Enum.find_index(names, &(&1 == col))} do
      {true, start} when is_integer(start) ->
        grid = parse_cells(text)
        socket = push_edit(socket, items, nil)
        missing = index + length(grid) - length(rows(socket, items))

        socket =
          Enum.reduce(1..missing//1, socket, fn _row, socket ->
            put_form(socket, form_module().add_form(ash_form(socket), path(socket, items)))
          end)

        scope = %{
          form: ash_form(socket),
          parent: ash_form(socket),
          context: socket.assigns.ash_sdui_context
        }

        row_forms = rows(socket, items)

        update_rows_params(socket, items, fn rows ->
          grid
          |> Enum.with_index(index)
          |> Enum.reduce(rows, fn {values, row_index}, rows ->
            cells =
              AshSDUI.Components.LineItems.cell_fields(
                columns,
                Enum.at(row_forms, row_index),
                scope
              )

            key = to_string(row_index)

            Map.put(
              rows,
              key,
              Map.merge(Map.get(rows, key, %{}), cell_values(cells, start, values))
            )
          end)
        end)

      _other ->
        socket
    end
  end

  defp parse_cells(text) do
    text
    |> String.split(["\r\n", "\n"])
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&String.split(&1, "\t"))
  end

  defp cell_values(cells, start, values) do
    values
    |> Enum.with_index(start)
    |> Enum.flat_map(fn {value, col_index} ->
      case Enum.at(cells, col_index) do
        %{readonly?: false, name: name} -> [{to_string(name), String.trim(value)}]
        _readonly_or_missing -> []
      end
    end)
    |> Map.new()
  end

  defp columns(socket, items) do
    socket.assigns.ash_sdui_view.nested_forms
    |> Enum.find(&(&1.name == items))
    |> AshSDUI.Components.LineItems.columns(ash_form(socket), socket.assigns.ash_sdui_context)
  end

  defp rows_snapshot(socket, items) do
    {_editable?, _reason, columns} = columns(socket, items)

    socket
    |> rows(items)
    |> Enum.with_index()
    |> Map.new(fn {row, index} ->
      values = Map.new(columns, &{to_string(&1.name), form_module().value(row, &1.name)})
      {to_string(index), Map.merge(values, form_module().params(row, hidden?: true))}
    end)
  end

  defp paste(socket, items, text) do
    config = items_config(socket, items)
    columns = Keyword.get(config, :paste, [])
    lookup = Keyword.get(config, :paste_lookup)

    lines =
      text
      |> String.split(["\r\n", "\n"], trim: true)
      |> Enum.with_index(1)
      |> Enum.map(fn {line, number} ->
        values = line |> String.split("\t") |> Enum.map(&String.trim/1)
        {number, Map.new(Enum.zip(columns, values))}
      end)

    {socket, report} =
      Enum.reduce(lines, {socket, []}, fn {number, row}, {socket, report} ->
        case run_lookup(lookup, row, socket) do
          {:ok, params} ->
            form = form_module().add_form(ash_form(socket), path(socket, items), params: params)
            {put_form(socket, form), report}

          {:error, message} ->
            {socket,
             report ++ [I18n.t("Row %{number}: %{message}", number: number, message: message)]}
        end
      end)

    update_state(socket, items, &Map.put(&1, :report, report))
  end

  defp run_lookup(nil, row, _socket),
    do: {:ok, Map.new(row, fn {key, value} -> {to_string(key), value} end)}

  defp run_lookup({mod, fun}, row, socket),
    do: apply(mod, fun, [row, ash_form(socket), socket.assigns.ash_sdui_context])

  defp remove_rows(socket, _items, []), do: socket

  defp remove_rows(socket, items, indices) do
    rows = rows(socket, items)

    batch =
      indices
      |> Enum.sort()
      |> Enum.flat_map(fn index ->
        case Enum.at(rows, index) do
          nil ->
            []

          row ->
            [
              %{
                index: index,
                params: form_module().params(row, hidden?: true),
                type: row.type,
                data: row.data
              }
            ]
        end
      end)

    form =
      batch
      |> Enum.map(& &1.index)
      |> Enum.sort(:desc)
      |> Enum.reduce(ash_form(socket), fn index, form ->
        form_module().remove_form(form, path(socket, items) <> "[#{index}]")
      end)

    socket
    |> put_form(form)
    |> update_state(items, &Map.update(&1, :undo, [batch], fn undo -> [batch | undo] end))
  end

  defp restore_rows(socket, items, batch) do
    Enum.reduce(batch, socket, fn %{index: index, params: params, type: type, data: data},
                                  socket ->
      opts = [params: params, type: type] ++ if(type == :update, do: [data: data], else: [])
      form = form_module().add_form(ash_form(socket), path(socket, items), opts)
      count = length(child_forms(form, items))

      order =
        0..(count - 2)//1
        |> Enum.to_list()
        |> List.insert_at(min(index, count - 1), count - 1)

      put_form(socket, form_module().sort_forms(form, [items], order))
    end)
  end

  defp update_rows_params(socket, items, fun) do
    form = ash_form(socket)
    params = form_module().params(form, hidden?: true, indexed_lists?: true)
    key = to_string(items)

    rows =
      Map.merge(rows_snapshot(socket, items), Map.get(params, key, %{}), fn _index, base, row ->
        Map.merge(base, row)
      end)

    put_form(socket, form_module().validate(form, Map.put(params, key, fun.(rows))))
  end

  defp with_items(socket, %{"line_items" => name}, fun) do
    items = String.to_existing_atom(name)

    if Enum.any?(socket.assigns.ash_sdui_view.nested_forms, &(&1.name == items)),
      do: fun.(socket, items),
      else: socket
  rescue
    ArgumentError -> socket
  end

  defp with_items(socket, _params, _fun), do: socket

  defp items_config(socket, items) do
    socket.assigns.ash_sdui_view.nested_forms
    |> Enum.find(&(&1.name == items))
    |> Map.get(:line_items)
    |> Kernel.||([])
  end

  defp rows(socket, items), do: child_forms(ash_form(socket), items)

  defp child_forms(form, items), do: AshSDUI.Components.LineItems.child_forms(form, items)

  defp index(%{"index" => index}) when is_binary(index), do: String.to_integer(index)
  defp index(%{"index" => index}) when is_integer(index), do: index

  defp get_state(socket, items, key, default) do
    socket.assigns
    |> Map.get(:ash_sdui_line_items, %{})
    |> Map.get(items, %{})
    |> Map.get(key, default)
  end

  defp update_state(socket, items, fun) do
    states = Map.get(socket.assigns, :ash_sdui_line_items, %{})

    assign(
      socket,
      :ash_sdui_line_items,
      Map.put(states, items, fun.(Map.get(states, items, %{})))
    )
  end

  defp ash_form(socket), do: socket.assigns.form.source

  defp put_form(socket, form), do: assign(socket, :form, to_form(form))

  defp path(socket, items) do
    Runtime.form_name(socket.assigns.ash_sdui_resource, socket.assigns.ash_sdui_opts) <>
      "[#{items}]"
  end

  defp form_module, do: Module.concat([AshPhoenix, Form])
end
