defmodule AshSDUI.LiveResource.GridEvents do
  @moduledoc """
  Server events for `AshSDUI.Components.LineItems`: add, remove, undo,
  selection, bulk edit, TSV paste and Enter on the last row.
  """

  import Phoenix.Component, only: [assign: 3, to_form: 1]

  alias AshSDUI.LiveResource.Runtime

  def handle("grid_add", params, socket) do
    with_grid(socket, params, fn socket, grid ->
      put_form(socket, form_module().add_form(ash_form(socket), path(socket, grid)))
    end)
  end

  def handle("grid_key", %{"key" => "Enter"} = params, socket) do
    with_grid(socket, params, fn socket, grid ->
      if index(params) == length(rows(socket, grid)) - 1 do
        put_form(socket, form_module().add_form(ash_form(socket), path(socket, grid)))
      else
        socket
      end
    end)
  end

  def handle("grid_remove", params, socket) do
    with_grid(socket, params, fn socket, grid ->
      socket
      |> remove_rows(grid, [index(params)])
      |> update_state(grid, &Map.put(&1, :selected, []))
    end)
  end

  def handle("grid_bulk_delete", params, socket) do
    with_grid(socket, params, fn socket, grid ->
      selected = get_state(socket, grid, :selected, [])

      socket
      |> remove_rows(grid, selected)
      |> update_state(grid, &Map.put(&1, :selected, []))
    end)
  end

  def handle("grid_undo", params, socket) do
    with_grid(socket, params, fn socket, grid ->
      case get_state(socket, grid, :undo, []) do
        [] ->
          socket

        [batch | rest] ->
          socket
          |> restore_rows(grid, batch)
          |> update_state(grid, &Map.put(&1, :undo, rest))
      end
    end)
  end

  def handle("grid_select", params, socket) do
    with_grid(socket, params, fn socket, grid ->
      index = index(params)

      update_state(socket, grid, fn state ->
        selected = Map.get(state, :selected, [])

        if index in selected,
          do: Map.put(state, :selected, List.delete(selected, index)),
          else: Map.put(state, :selected, Enum.sort([index | selected]))
      end)
    end)
  end

  def handle("grid_bulk", %{"ash_sdui_bulk" => bulk}, socket) do
    Enum.reduce(bulk, socket, fn {grid_name, values}, socket ->
      with_grid(socket, %{"grid" => grid_name}, fn socket, grid ->
        values = Map.reject(values, fn {_key, value} -> value in [nil, ""] end)
        selected = get_state(socket, grid, :selected, [])

        update_rows_params(socket, grid, fn rows ->
          Map.new(rows, fn {key, row} ->
            if String.to_integer(key) in selected,
              do: {key, Map.merge(row, values)},
              else: {key, row}
          end)
        end)
      end)
    end)
  end

  def handle("grid_paste", %{"ash_sdui_paste" => pasted}, socket) do
    Enum.reduce(pasted, socket, fn {grid_name, text}, socket ->
      with_grid(socket, %{"grid" => grid_name}, fn socket, grid ->
        paste(socket, grid, text)
      end)
    end)
  end

  def handle(_event, _params, socket), do: socket

  defp paste(socket, grid, text) do
    config = grid_config(socket, grid)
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
            form = form_module().add_form(ash_form(socket), path(socket, grid), params: params)
            {put_form(socket, form), report}

          {:error, message} ->
            {socket, report ++ ["Row #{number}: #{message}"]}
        end
      end)

    update_state(socket, grid, &Map.put(&1, :report, report))
  end

  defp run_lookup(nil, row, _socket),
    do: {:ok, Map.new(row, fn {key, value} -> {to_string(key), value} end)}

  defp run_lookup({mod, fun}, row, socket),
    do: apply(mod, fun, [row, ash_form(socket), socket.assigns.ash_sdui_context])

  defp remove_rows(socket, _grid, []), do: socket

  defp remove_rows(socket, grid, indices) do
    rows = rows(socket, grid)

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
        form_module().remove_form(form, path(socket, grid) <> "[#{index}]")
      end)

    socket
    |> put_form(form)
    |> update_state(grid, &Map.update(&1, :undo, [batch], fn undo -> [batch | undo] end))
  end

  defp restore_rows(socket, grid, batch) do
    Enum.reduce(batch, socket, fn %{index: index, params: params, type: type, data: data},
                                  socket ->
      opts = [params: params, type: type] ++ if(type == :update, do: [data: data], else: [])
      form = form_module().add_form(ash_form(socket), path(socket, grid), opts)
      count = length(child_forms(form, grid))

      order =
        0..(count - 2)//1
        |> Enum.to_list()
        |> List.insert_at(min(index, count - 1), count - 1)

      put_form(socket, form_module().sort_forms(form, [grid], order))
    end)
  end

  defp update_rows_params(socket, grid, fun) do
    form = ash_form(socket)
    params = form_module().params(form, hidden?: true, indexed_lists?: true)
    key = to_string(grid)
    params = Map.update(params, key, %{}, fun)
    put_form(socket, form_module().validate(form, params))
  end

  defp with_grid(socket, %{"grid" => name}, fun) do
    grid = String.to_existing_atom(name)

    if Enum.any?(socket.assigns.ash_sdui_view.nested_forms, &(&1.name == grid)),
      do: fun.(socket, grid),
      else: socket
  rescue
    ArgumentError -> socket
  end

  defp with_grid(socket, _params, _fun), do: socket

  defp grid_config(socket, grid) do
    socket.assigns.ash_sdui_view.nested_forms
    |> Enum.find(&(&1.name == grid))
    |> Map.get(:grid)
    |> Kernel.||([])
  end

  defp rows(socket, grid), do: child_forms(ash_form(socket), grid)

  defp child_forms(form, grid), do: AshSDUI.Components.LineItems.child_forms(form, grid)

  defp index(%{"index" => index}) when is_binary(index), do: String.to_integer(index)
  defp index(%{"index" => index}) when is_integer(index), do: index

  defp get_state(socket, grid, key, default) do
    socket.assigns |> Map.get(:ash_sdui_grid, %{}) |> Map.get(grid, %{}) |> Map.get(key, default)
  end

  defp update_state(socket, grid, fun) do
    states = Map.get(socket.assigns, :ash_sdui_grid, %{})
    assign(socket, :ash_sdui_grid, Map.put(states, grid, fun.(Map.get(states, grid, %{}))))
  end

  defp ash_form(socket), do: socket.assigns.form.source

  defp put_form(socket, form), do: assign(socket, :form, to_form(form))

  defp path(socket, grid) do
    Runtime.form_name(socket.assigns.ash_sdui_resource, socket.assigns.ash_sdui_opts) <>
      "[#{grid}]"
  end

  defp form_module, do: Module.concat([AshPhoenix, Form])
end
